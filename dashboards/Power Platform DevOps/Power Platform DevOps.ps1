New-UDApp -Pages @(
    # Home page - Project list
    $appId = "bd351aed-6bfb-4ef5-96e0-64d8659da6aa"  # Your service principal app ID
    $clientSecret = "9Zk8Q~t2Od-0zGVVIg5Ok1RJ_BzxEyXj5N6.1bjO"  # Should be set in PSU
    $TenantId = "af3de6f8-2457-4c67-aeb7-4832f1fc83e5"

    New-UDPage -Name "Home" -Url "/" -Content {
        #TODO: store in a secret somewhere
        $Session:PAT = "4rReH3k0tcU5wTyIRTw2ENfrGMFCRbkSuHdN48059YqFxyIFvdptJQQJ99CAACAAAAAy9ZRYAAAGAZDO1B6K"
    
        # Display title
        New-UDTypography -Text "Power Platform DevOps Projects" -Variant h4
        
        ###############
        #
        #   List Existing PPDO Projects
        #
        ###############
        New-UDDynamic -Id "dynamicProjectList" -Content {
            $jsonOutput = Invoke-PSUScript -Name "Get-PPDOProjects.ps1" -Wait
            
            # Parse the JSON output
            $projects = $jsonOutput | ConvertFrom-Json
            $projectArray = @($projects)
            
            # Display projects
            if ($projectArray.Count -gt 0) {
                New-UDTypography -Text "Select a project to load its configurations:" -Variant body1
                New-UDList -Content {
                    foreach ($proj in $projectArray) {
                        $projToDelete = $proj.Name

                        New-UDListItem -Label $proj.Name -SubTitle "Last Modified: $($proj.LastWriteTime)" -OnClick {
                            # Navigate to project page using query parameter
                            Invoke-UDRedirect -Url "/project?name=$($proj.Name)"
                        } -SecondaryAction {
                            New-UDIconButton -Id "btnDelete_$($projToDelete -replace '\s','')" -Icon (New-UDIcon -Icon trash) -OnClick {
                                $invokeDelete = Invoke-PSUScript -Name "Delete-PPDOProject.ps1" -ProjectName $projToDelete -PAT $Session:PAT -Wait
                                # $job | Wait-PSUJob | Out-Null
                                # $invokeDelete = Get-PSUJobPipelineOutput -Job $job

                                if ($invokeDelete -and $invokeDelete.Succeeded) {
                                    Show-UDToast -Message $invokeDelete.Message -Duration 5000 -MessageColor green
                                    # Refresh the project list
                                    Sync-UDElement -Id "dynamicProjectList"
                                } elseif ($invokeDelete) {
                                    Show-UDToast -Message $invokeDelete.Message -Duration 5000 -MessageColor red
                                } else {
                                    Show-UDToast -Message "No result returned from delete script" -Duration 5000 -MessageColor orange
                                }
                            } -ShowLoading
                        }
                    }
                }
            } else {
                New-UDTypography -Text "No projects found" -Variant h6
            }
        } -LoadingComponent {
            New-UDTypography -Text "Loading projects..." -Variant body2
            New-UDProgress -Circular -Size small
        }

        ###############
        #
        #   Create A New PPDO Project
        #
        ###############
        New-UDButton -Text "Create New Project" -OnClick {
            # Initialize wizard step in session
            $Session:WizardStep = 1
            
            Show-UDModal -Content {
                New-UDDynamic -Id "dynWizardContent" -Content {
                    if ($Session:WizardStep -eq 1) {
                        New-UDTypography -Text "Create New PPDO Project - Step 1 of 2" -Variant h5
                        New-UDTypography -Text "Basic Configuration" -Variant h6
                        
                        New-UDStack -Direction column -Spacing 2 -Content {
                            New-UDTextbox -Id "projectName" -Label "Project Name" -Placeholder "What will you call your new project?" -OnChange {
                                $Session:NewRepositoryName = $EventData
                            }
                            
                            # Azure Subscription Selection
                            New-UDDynamic -Id "dynSubscriptionSelect" -Content {
                                # Fetch subscriptions from Azure
                                $subsResult = Invoke-PSUScript -Name "Get-AzureSubscriptions.ps1" -Wait
                                $subs = ($subsResult | ConvertFrom-Json).Data

                                # Store subscriptions in session state for later lookup
                                $Session:AzureSubscriptions = $subs

                                if ($subs -and $subs.Count -gt 0) {
                                    New-UDSelect -Id "selAzureSubscription" -Label "Azure Subscription" -Option {
                                        foreach ($sub in $subs) {
                                            New-UDSelectOption -Name "$($sub.Name)" -Value $sub.Id
                                        }
                                    } -OnChange {
                                        # When subscription changes, refresh Key Vault dropdown
                                        Sync-UDElement -Id "dynKeyVaultSelect"
                                    }
                                } else {
                                    New-UDAlert -Severity warning -Text "No Azure subscriptions found. Please verify PSU's Azure authentication."
                                }
                            } -LoadingComponent {
                                New-UDTypography -Text "Fetching Azure Subscriptions..." -Variant body2
                                New-UDProgress -Circular -Size small
                            }

                            New-UDDynamic -Id "dynKeyVaultSelect" -Content {
                                $selectedSubId = (Get-UDElement -Id "selAzureSubscription").value
                                
                                if ($selectedSubId) {
                                    New-UDDynamic -Content {
                                        $keyVaultsResult = Invoke-PSUScript -Name "Get-AzureKeyVaults.ps1" -SubscriptionId $selectedSubId -Wait
                                        $keyVaults = ($keyVaultsResult | ConvertFrom-Json).Data
                                        
                                        if ($keyVaults -and $keyVaults.Count -gt 0) {
                                            New-UDSelect -Id "selAzureKeyVault" -Label "Azure Key Vault" -Option {
                                                foreach ($kv in $keyVaults) {
                                                    New-UDSelectOption -Name $kv.VaultName -Value $kv.VaultName
                                                }
                                            } -OnChange {
                                                Sync-UDElement -Id "dynAdoProjSelect"
                                            }
                                        } else {
                                            New-UDAlert -Severity warning -Text "No Key Vaults found in this subscription."
                                        }
                                    } -LoadingComponent {
                                        New-UDTypography -Text "Fetching Key Vaults..." -Variant body2
                                        New-UDProgress -Circular -Size small
                                    }
                                }
                            }
                            
                            # ADO Organization Input
                            New-UDDynamic -Id "dynAdoProjSelect" -Content {
                                $selectedKeyVaultName = (Get-UDElement -Id "selAzureKeyVault").value

                                if ($selectedKeyVaultName) {
                                    New-UDTextbox -Id "txtAdoOrg" -Label "Azure DevOps Organization" -Placeholder "Enter your ADO organization name"
                                }
                            }
                        }
                        
                        # Step 1 Buttons
                        New-UDStack -Direction row -Content {
                            New-UDButton -Text "Next" -OnClick {
                                # Validate Step 1 inputs
                                $projectName = (Get-UDElement -Id "projectName").value
                                $subscriptionId = (Get-UDElement -Id "selAzureSubscription").value
                                $keyVaultName = (Get-UDElement -Id "selAzureKeyVault").value
                                $adoOrg = (Get-UDElement -Id "txtAdoOrg").value
                                
                                if ([string]::IsNullOrWhiteSpace($projectName)) {
                                    Show-UDToast -Message "Please enter a project name" -Duration 5000 -MessageColor red
                                    return
                                }
                                
                                if ([string]::IsNullOrWhiteSpace($subscriptionId)) {
                                    Show-UDToast -Message "Please select an Azure subscription" -Duration 5000 -MessageColor red
                                    return
                                }
                                
                                if ([string]::IsNullOrWhiteSpace($keyVaultName)) {
                                    Show-UDToast -Message "Please select a Key Vault" -Duration 5000 -MessageColor red
                                    return
                                }
                                
                                if ([string]::IsNullOrWhiteSpace($adoOrg)) {
                                    Show-UDToast -Message "Please enter an Azure DevOps organization" -Duration 5000 -MessageColor red
                                    return
                                }
                                
                                # Store Step 1 data in session
                                $Session:ProjectName = $projectName
                                $Session:SubscriptionId = $subscriptionId
                                $Session:SubscriptionName = ($Session:AzureSubscriptions | Where-Object { $_.Id -eq $subscriptionId }).Name
                                $Session:KeyVaultName = $keyVaultName
                                $Session:AdoOrg = $adoOrg
                                
                                # Move to Step 2
                                $Session:WizardStep = 2
                                Sync-UDElement -Id "dynWizardContent"
                            } -ShowLoading
                            
                            New-UDButton -Text "Cancel" -OnClick {
                                Hide-UDModal
                            }
                        }
                    } elseif ($Session:WizardStep -eq 2) {
                        # Step 2: Additional Settings
                        New-UDTypography -Text "Create New Project - Step 2 of 2" -Variant h5
                        New-UDTypography -Text "Additional Settings" -Variant h6
                        
                        New-UDStack -Direction column -Spacing 2 -Content {
                            New-UDTypography -Text "Project Name: $($Session:ProjectName)" -Variant body1
                            New-UDTypography -Text "Azure Subscription: $($Session:SubscriptionName)" -Variant body1
                            New-UDTypography -Text "Key Vault: $($Session:KeyVaultName)" -Variant body1
                            New-UDTypography -Text "ADO Organization: $($Session:AdoOrg)" -Variant body1
                            
                            New-UDElement -Tag "div" -Attributes @{ style = @{ marginTop = "20px" } }
                            
                            New-UDDynamic -Id "dynGetAdoProjects" -Content {
                                $projectsResult = Invoke-PSUScript -Name "Get-AdoProjects.ps1" -OrganizationName $Session:AdoOrg -PAT $Session:PAT -Wait
                                $adoProjects = ($projectsResult | ConvertFrom-Json).Data

                                if ($adoProjects -and $adoProjects.Count -gt 0) {
                                    New-UDSelect -Id "selAdoProject" -Label "ADO Project" -Option {
                                        foreach ($adoProject in $adoProjects) {
                                            New-UDSelectOption -Name "$($adoProject.Name)" -Value $adoProject.Name
                                        }
                                    } -OnChange {
                                        $Session:AdoProjectName = $EventData
                                    }
                                } else {
                                    New-UDAlert -Severity warning -Text "No ADO Projects found in Org: $($Session:AdoOrg). Please verify PSU's Azure authentication."
                                }
                            } -LoadingComponent {
                                New-UDTypography -Text "Fetching ADO Projects..." -Variant body2
                                New-UDProgress -Circular -Size small
                            }

                            New-UDDynamic -Id "dynSelPpEnvs" -Content {
                                $ppEnvsResults = Invoke-PSUScript -Name "Get-PowerPlatformEnvs.ps1" -TenantId $TenantId -Wait
                                
                                # Get the actual result object (last item in output if multiple items returned)
                                $result = if ($ppEnvsResults -is [array]) { $ppEnvsResults[-1] } else { $ppEnvsResults }
                                $ppEnvs = $result.Environments

                                if ($ppEnvs -and $ppEnvs.Count -gt 0) {
                                    # Store environments in session for lookup
                                    $Session:PowerPlatformEnvs = $ppEnvs
                                    
                                    New-UDSelect -Id "selSourcePpEnv" -Label "Source Environment" -Option {
                                        foreach ($ppEnv in $ppEnvs) {
                                            New-UDSelectOption -Name "$($ppEnv.Name)" -Value $ppEnv.Name
                                        }
                                    } -OnChange {
                                        $Session:SourceEnvName = $EventData
                                        $selectedEnv = $Session:PowerPlatformEnvs | Where-Object { $_.Name -eq $EventData }
                                        $Session:SourceEnvUrl = $selectedEnv.EnvironmentUrl
                                    }

                                    New-UDSelect -Id "selTargetPpEnv" -Label "Target Environment" -Option {
                                        foreach ($ppEnv in $ppEnvs) {
                                            New-UDSelectOption -Name "$($ppEnv.Name)" -Value $ppEnv.Name
                                        }
                                    } -OnChange {
                                        $Session:TargetEnvName = $EventData
                                        $selectedEnv = $Session:PowerPlatformEnvs | Where-Object { $_.Name -eq $EventData }
                                        $Session:TargetEnvUrl = $selectedEnv.EnvironmentUrl
                                    }
                                } else {
                                    New-UDAlert -Severity warning -Text "No Power Platform environments found in Tenant $($TenantId) Please verify PSU's Azure authentication."
                                }
                            } -LoadingComponent {
                                New-UDTypography -Text "Fetching Power Platform environments..." -Variant body2
                                New-UDProgress -Circular -Size small
                            }
                            
                            # Progress indicator for project creation
                            New-UDDynamic -Id "dynCreateProgress" -Content {
                                if ($Session:CreatingProject) {
                                    New-UDStack -Direction column -Content {
                                        New-UDTypography -Text $Session:CreateStatus -Variant body1
                                        New-UDProgress -PercentComplete $Session:CreateProgress
                                    }
                                }
                            }
                        }
                        
                        # Step 2 Buttons
                        New-UDStack -Direction row -Content {
                            New-UDButton -Text "Back" -OnClick {
                                $Session:WizardStep = 1
                                Sync-UDElement -Id "dynWizardContent"
                            } -ShowLoading
                            
                            New-UDButton -Text "Create Project" -OnClick {
                                # Use app registration identity for git commits
                                $gitUserName = "PSU App Registration"
                                $gitUserEmail = "noreply@$($TenantId).onmicrosoft.com"
                                
                                # Get the repository name - use NewRepositoryName if set, otherwise use ProjectName
                                $repositoryName = if ($Session:NewRepositoryName) { $Session:NewRepositoryName } else { $Session:ProjectName }
                                
                                # Initialize progress tracking
                                $Session:CreatingProject = $true
                                $Session:CreateProgress = 0
                                $Session:CreateStatus = "Initializing..."
                                Sync-UDElement -Id "dynCreateProgress"
                                
                                # Start the script without -Wait
                                $job = Invoke-PSUScript -Name "Add-PPDOProject.ps1" `
                                    -ProjectName $Session:ProjectName `
                                    -TenantId $TenantId `
                                    -AdoOrg $Session:AdoOrg `
                                    -AdoProjectName $Session:AdoProjectName `
                                    -RepositoryName $repositoryName `
                                    -KeyVaultName $Session:KeyVaultName `
                                    -SubscriptionId $Session:SubscriptionId `
                                    -SubscriptionName $Session:SubscriptionName `
                                    -PAT $Session:PAT `
                                    -AppId $appId `
                                    -ClientSecret $clientSecret `
                                    -GitUserName $gitUserName `
                                    -GitUserEmail $gitUserEmail `
                                    -SourcePowerPlatformEnvName $Session:SourceEnvName `
                                    -SourcePowerPlatformEnvUrl $Session:SourceEnvUrl `
                                    -TargetPowerPlatformEnvName $Session:TargetEnvName `
                                    -TargetPowerPlatformEnvUrl $Session:TargetEnvUrl
                                
                                # Poll for progress updates
                                while ($job.Status -eq 'Running' -or $job.Status -eq 'Queued') {
                                    $progress = Get-PSUCache -Key "CreateProgress_$($Session:ProjectName)"
                                    $status = Get-PSUCache -Key "CreateStatus_$($Session:ProjectName)"
                                    
                                    if ($progress) {
                                        $Session:CreateProgress = $progress
                                    }
                                    if ($status) {
                                        $Session:CreateStatus = $status
                                    }
                                    
                                    Sync-UDElement -Id "dynCreateProgress"
                                    Start-Sleep -Milliseconds 500
                                    
                                    # Refresh job status
                                    $job = Get-PSUJob -Id $job.Id
                                }
                                
                                # Get final result from pipeline output (returns objects)
                                $pipelineOutput = Get-PSUJobPipelineOutput -Job $job
                                $invokeProjectCreate = if ($pipelineOutput -is [array]) { $pipelineOutput[-1] } else { $pipelineOutput }
                                
                                # Final progress update
                                $Session:CreateProgress = 100
                                $Session:CreateStatus = "Complete!"
                                Sync-UDElement -Id "dynCreateProgress"
                                
                                Start-Sleep -Seconds 1
                                $Session:CreatingProject = $false

                                if ($invokeProjectCreate -and $invokeProjectCreate.Succeeded) {
                                    $message = if ($invokeProjectCreate.Message) { $invokeProjectCreate.Message } else { "Project created successfully!" }
                                    Show-UDToast -Message $message -Duration 5000 -MessageColor green
                                    Hide-UDModal
                                    # Refresh the project list
                                    Sync-UDElement -Id "dynamicProjectList"
                                } elseif ($invokeProjectCreate) {
                                    $message = if ($invokeProjectCreate.Message) { $invokeProjectCreate.Message } else { "Project creation failed." }
                                    Show-UDToast -Message $message -Duration 5000 -MessageColor red
                                } else {
                                    Show-UDToast -Message "Project creation completed but result is unavailable." -Duration 5000 -MessageColor orange
                                }
                            } -ShowLoading
                            
                            New-UDButton -Text "Cancel" -OnClick {
                                Hide-UDModal
                            }
                        }
                    }
                }
            } -FullWidth -MaxWidth "md" -Persistent
        }

        New-UDButton -Id "btnCloneExistingPpdoProject" -Text "Clone Existing" -OnClick {
            Invoke-PSUScript -Name "Clone-PPDOProjects.ps1" -Wait
        }
    }
    
    ###############
    #
    #   Project detail page (using query parameter)
    #
    ###############
    New-UDPage -Name "Project" -Url "/project" -Content {
        # Get project name from query parameter
        $projectName = $Query['name']
        $decodedProjectName = [System.Web.HttpUtility]::UrlDecode($projectName)
        
        # Check if we need to load a different project (or first load)
        if ($Session:CurrentProjectName -ne $decodedProjectName) {
            # Load new project data
            $Session:CurrentProjectName = $decodedProjectName
            $Session:CurrentProjectData = Invoke-PSUScript -Name "Load-PPDOProject.ps1" -ProjectName $decodedProjectName -Wait
        }
        
        # Back button
        New-UDButton -Text "← Back to Projects" -OnClick {
            Invoke-UDRedirect -Url "/"
        }
        
        # Project header and Edit button
        New-UDStack -Direction row -Content {
            New-UDTypography -Text "Project: $decodedProjectName" -Variant h4
            New-UDButton -Text "Edit Project Settings" -Icon (New-UDIcon -Icon edit) -OnClick {
                # Load current settings
                $currentSettings = Invoke-PSUScript -Name "Load-PPDOProject.ps1" -ProjectName $decodedProjectName -Wait
                
                Show-UDModal -Content {
                    New-UDTypography -Text "Edit Project Settings" -Variant h5
                            
                    New-UDStack -Direction column -Content {
                        # General Project Settings Section
                        New-UDStack -Direction column -Content {
                            New-UDTypography -Text "General Settings" -Variant h6
                            New-UDDivider
                            New-UDStack -Spacing 1 -Content {
                                New-UDTextbox -Id "txtOrgName" -Label "Organization Name" -Value $currentSettings.OrgName
                                New-UDTextbox -Id "txtAdoProject" -Label "Azure DevOps Project" -Value $currentSettings.AdoProject
                                New-UDTextbox -Id "txtAdoRepository" -Label "Azure DevOps Repository" -Value $currentSettings.RepositoryName
                                New-UDTextbox -Id "txtAdoEnvName" -Label "ADO Environment Name" -Value $currentSettings.AdoEnvName
                                New-UDTextbox -Id "txtAdoPipelineId" -Label "ADO Pipeline ID" -Value $currentSettings.AdoPipelineId
                                New-UDTextbox -Id "txtAdoVarGroupId" -Label "ADO Variable Group ID" -Value $currentSettings.AdoVarGroupId
                            }
                        }
                        New-UDElement -Tag "br"
                            
                        # Azure Settings Section
                        New-UDStack -Direction column -Content {
                            New-UDTypography -Text "Azure Settings" -Variant h6
                            New-UDDivider
                            New-UDStack -Spacing 1 -Content {
                                New-UDTextbox -Id "txtAzureSubscriptionId" -Label "Azure Subscription ID" -Value $currentSettings.AzureSubscriptionId
                                New-UDTextbox -Id "txtAzureSubscriptionName" -Label "Azure Subscription Name" -Value $currentSettings.AzureSubscriptionName
                                New-UDTextbox -Id "txtConnectedAkv" -Label "Azure Key Vault Name" -Value $currentSettings.ConnectedAkv
                                New-UDTextbox -Id "txtTenantId" -Label "Tenant ID" -Value $currentSettings.TenantId
                                New-UDTextbox -Id "txtClientId" -Label "Client ID" -Value $currentSettings.ClientID
                                New-UDTextbox -Id "txtClientSecretName" -Label "Client Secret Name (in AKV)" -Value $currentSettings.ClientSecretNameInAkv
                            }
                        }
                        New-UDElement -Tag "br"
                    
                        # Power Platform Settings Section
                        New-UDStack -Direction column -Content {
                            New-UDTypography -Text "Power Platform Settings" -Variant h6
                            New-UDDivider
                            New-UDStack -Spacing 1 -Content {
                                New-UDTextbox -Id "txtPowerPlatformEnvName" -Label "Environment Name" -Value $currentSettings.PowerPlatformEnvName
                                New-UDTextbox -Id "txtPowerPlatformEnvUrl" -Label "Environment URL" -Value $currentSettings.PowerPlatformEnvUrl
                            }
                        }
                    }
                    
                    # Action Buttons
                    New-UDStack -Direction row -Content {
                        New-UDButton -Text "Save All Changes" -OnClick {
                            # Gather all updated values
                            $updates = @{
                                OrgName = (Get-UDElement -Id "txtOrgName").value
                                Project = (Get-UDElement -Id "txtAdoProject").value
                                CICDFriendlyName = (Get-UDElement -Id "txtAdoEnvName").value
                                CIPipeLineId = (Get-UDElement -Id "txtAdoPipelineId").value
                                CICDVarGroupID = (Get-UDElement -Id "txtAdoVarGroupId").value
                                selectedSubscription = (Get-UDElement -Id "txtAzureSubscriptionId").value
                                selectedSubscriptionName = (Get-UDElement -Id "txtAzureSubscriptionName").value
                                AzureKeyVaultName = (Get-UDElement -Id "txtConnectedAkv").value
                                TenantID = (Get-UDElement -Id "txtTenantId").value
                                ClientID = (Get-UDElement -Id "txtClientId").value
                                ClientSecretAKVName = (Get-UDElement -Id "txtClientSecretName").value
                                CICDEnvironmentName = (Get-UDElement -Id "txtPowerPlatformEnvName").value
                                CICDEnvironmentURL = (Get-UDElement -Id "txtPowerPlatformEnvUrl").value
                            }
                                
                            # Call script to update all properties
                            $updateResult = Invoke-PSUScript -Name "Update-PPDOProject.ps1" -ProjectName $decodedProjectName -Updates ($updates | ConvertTo-Json) -Wait
                            
                            if ($updateResult.Succeeded) {
                                # Refresh the cached project data after successful update
                                $Session:CurrentProjectData = Invoke-PSUScript -Name "Load-PPDOProject.ps1" -ProjectName $decodedProjectName -Wait
                                
                                Show-UDToast -Message "All settings updated successfully!" -Duration 3000 -MessageColor green
                                Hide-UDModal
                                Sync-UDElement -Id "projectDetails"
                            } else {
                                Show-UDToast -Message "Failed to update: $($updateResult.Message)" -Duration 5000 -MessageColor red
                            }
                        } -ShowLoading
                        
                        New-UDButton -Text "Cancel" -OnClick {
                            Hide-UDModal
                        }
                    }
                } -FullWidth -MaxWidth "md" -Persistent
            } -ShowLoading
        }

        ###############
        #
        # Load and display project configuration (read-only)
        #
        ###############
        New-UDDynamic -Id "projectDetails" -Content {
            # Use cached project data from session
            $invokeProjectLoad = $Session:CurrentProjectData
            
            New-UDGrid -Container -Content {
                # General Project Settings Card
                New-UDGrid -Item -ExtraSmallSize 12 -MediumSize 6 -Content {
                    New-UDCard -Title "Azure DevOps Configurations" -Content {
                        New-UDStack -Direction column -Content {
                            New-UDElement -Tag "div" -Content {
                                New-UDElement -Tag "strong" -Content { "Organization Name: " }
                                "$($invokeProjectLoad.OrgName)"
                            }
                            New-UDElement -Tag "div" -Content {
                                New-UDElement -Tag "strong" -Content { "Azure DevOps Project: " }
                                "$($invokeProjectLoad.AdoProject)"
                            }
                            New-UDElement -Tag "div" -Content {
                                New-UDElement -Tag "strong" -Content { "Azure DevOps Repository: " }
                                "$($invokeProjectLoad.RepositoryName)"
                            }
                            New-UDElement -Tag "div" -Content {
                                New-UDElement -Tag "strong" -Content { "Azure DevOps Repository ID: " }
                                "$($invokeProjectLoad.RepositoryId)"
                            }
                            New-UDElement -Tag "div" -Content {
                                New-UDElement -Tag "strong" -Content { "Azure DevOps Environment: " }
                                "$($invokeProjectLoad.AdoEnvName)"
                            }
                            New-UDElement -Tag "div" -Content {
                                New-UDElement -Tag "strong" -Content { "Azure DevOps Pipeline ID: " }
                                "$($invokeProjectLoad.AdoPipelineId)"
                            }
                            New-UDElement -Tag "div" -Content {
                                New-UDElement -Tag "strong" -Content { "Azure DevOps Variable Group ID: " }
                                "$($invokeProjectLoad.AdoVarGroupId)"
                            }
                        }
                    }
                }
                
                # Azure Settings Card
                New-UDGrid -Item -ExtraSmallSize 12 -MediumSize 6 -Content {
                    New-UDCard -Title "Azure Configurations" -Content {
                        New-UDStack -Direction column -Content {
                            New-UDElement -Tag "div" -Content {
                                New-UDElement -Tag "strong" -Content { "Tenant ID: " }
                                "$($invokeProjectLoad.TenantId)"
                            }
                            New-UDElement -Tag "div" -Content {
                                New-UDElement -Tag "strong" -Content { "Subscription: " }
                                "$($invokeProjectLoad.AzureSubscriptionName)"
                            }
                            New-UDElement -Tag "div" -Content {
                                New-UDElement -Tag "strong" -Content { "Subscription ID: " }
                                "$($invokeProjectLoad.AzureSubscriptionId)"
                            }
                            New-UDElement -Tag "div" -Content {
                                New-UDElement -Tag "strong" -Content { "Key Vault: " }
                                "$($invokeProjectLoad.ConnectedAkv)"
                            }
                            New-UDElement -Tag "div" -Content {
                                New-UDElement -Tag "strong" -Content { "Client ID: " }
                                "$($invokeProjectLoad.ClientID)"
                            }
                            New-UDElement -Tag "div" -Content {
                                New-UDElement -Tag "strong" -Content { "Client Secret Name: " }
                                "$($invokeProjectLoad.ClientSecretNameInAkv)"
                            }
                        }
                    }
                }
                
                # Power Platform Settings Card
                New-UDGrid -Item -ExtraSmallSize 12 -Content {
                    New-UDCard -Title "Power Platform Configurations" -Content {
                        New-UDStack -Direction column -Content {
                            New-UDElement -Tag "div" -Content {
                                New-UDElement -Tag "strong" -Content { "Source Environment Name: " }
                                "$($invokeProjectLoad.SourcePowerPlatformEnvName)"
                            }
                            New-UDElement -Tag "div" -Content {
                                New-UDElement -Tag "strong" -Content { "Source Environment URL: " }
                                "$($invokeProjectLoad.SourcePowerPlatformEnvUrl)"
                            }
                            New-UDElement -Tag "div" -Content {
                                New-UDElement -Tag "strong" -Content { "Target Environment Name: " }
                                "$($invokeProjectLoad.TargetPowerPlatformEnvName)"
                            }
                            New-UDElement -Tag "div" -Content {
                                New-UDElement -Tag "strong" -Content { "Target Environment URL: " }
                                "$($invokeProjectLoad.TargetPowerPlatformEnvUrl)"
                            }
                        }
                    }
                }
            }
        } -LoadingComponent {
            New-UDTypography -Text "Fetching project settings..." -Variant body2
            New-UDProgress -Circular -Size small
        }

        ###############
        #
        # Load and display solutions from configured source and target environments
        #
        ###############
        New-UDDynamic -Id "dynSolutionsContent" -Content {
            # Action buttons for solutions
            New-UDStack -Direction row -Spacing 2 -Content {
                New-UDButton -Text "Add Solution" -Icon (New-UDIcon -Icon plus) -OnClick {
                    Show-UDModal -Content {
                        New-UDTypography -Text "Add New Solution" -Variant h5
                        
                        New-UDDynamic -Id "dynNewSolutionForm" -Content {
                            # Fetch publishers from environment - returns array directly
                            $publishers = Invoke-PSUScript -Name "Get-PowerPlatformPublishers.ps1" -Wait
                            
                            if ($null -eq $publishers) {
                                $publishers = @()
                            }
                            
                            New-UDStack -Direction column -Spacing 2 -Content {
                                New-UDTextbox -Id "txtNewSolutionName" -Label "Solution Unique Name" -Placeholder "e.g., mysolution (no spaces)"
                                
                                if ($publishers.Count -gt 0) {
                                    New-UDSelect -Id "selectPublisher" -Label "Publisher" -Option {
                                        foreach ($pub in $publishers) {
                                            New-UDSelectOption -Name "$($pub.FriendlyName) ($($pub.Prefix)_)" -Value $pub.UniqueName
                                        }
                                    }
                                } else {
                                    New-UDTypography -Text "No publishers found. Please create a publisher in the environment first." -Variant body2 -Style @{color = 'orange'}
                                }
                                
                                New-UDStack -Direction row -Content {
                                    New-UDButton -Text "Create Solution" -OnClick {
                                        $solutionName = (Get-UDElement -Id "txtNewSolutionName").value
                                        $publisherName = (Get-UDElement -Id "selectPublisher").value
                                        
                                        if ([string]::IsNullOrWhiteSpace($solutionName)) {
                                            Show-UDToast -Message "Please enter a solution name" -Duration 5000 -MessageColor red
                                            return
                                        }
                                        
                                        if ([string]::IsNullOrWhiteSpace($publisherName)) {
                                            Show-UDToast -Message "Please select a publisher" -Duration 5000 -MessageColor red
                                            return
                                        }
                                        
                                        # Use cached project data from session
                                        $projectData = $Session:CurrentProjectData
                                        
                                        # Call script to create new solution with correct parameters
                                        $result = Invoke-PSUScript -Name "New-DataverseSolution.ps1" `
                                            -SolutionName $solutionName `
                                            -PublisherName $publisherName `
                                            -TenantId $TenantId `
                                            -EnvironmentUrl $projectData.TargetPowerPlatformEnvUrl `
                                            -AppId $projectData.ClientId `
                                            -ClientSecret $projectData.ClientSecret `
                                            -ProjectName $decodedProjectName `
                                            -Wait
                                        
                                        if ($result -and $result.Succeeded) {
                                            Show-UDToast -Message "Solution created successfully" -Duration 3000 -MessageColor green
                                            # Refresh project data in session to reflect new solution
                                            $Session:CurrentProjectData = Invoke-PSUScript -Name "Load-PPDOProject.ps1" -ProjectName $decodedProjectName -Wait
                                            Hide-UDModal
                                            Sync-UDElement -Id "dynSolutionsContent"
                                        } else {
                                            $errorMsg = if ($result.Message) { $result.Message } else { "Failed to create solution" }
                                            Show-UDToast -Message $errorMsg -Duration 5000 -MessageColor red
                                        }
                                    } -ShowLoading
                                    
                                    New-UDButton -Text "Cancel" -OnClick {
                                        Hide-UDModal
                                    }
                                }
                            }
                        } -LoadingComponent {
                            New-UDTypography -Text "Preparing form..." -Variant body2
                            New-UDProgress -Circular -Size small
                        }
                    } -FullWidth -MaxWidth "sm" -Persistent
                } -ShowLoading
                
                New-UDButton -Text "Import Solutions" -Icon (New-UDIcon -Icon download) -OnClick {
                    Show-UDModal -Content {
                        New-UDTypography -Text "Import Solutions from Source Environment" -Variant h5
                        New-UDTypography -Text "Select solutions to import from the source environment into the repository" -Variant body2
                        
                        New-UDDynamic -Id "dynImportSolutionsList" -Content {
                            # Fetch available solutions from source environment
                            # This would list solutions that aren't already in the repo
                            New-UDStack -Direction column -Spacing 2 -Content {
                                New-UDTypography -Text "Fetching available solutions..." -Variant body1
                                
                                # Placeholder for solution selection checkboxes
                                # need to fetch and list solutions here
                                
                                New-UDStack -Direction row -Content {
                                    New-UDButton -Text "Import Selected" -OnClick {
                                        # Call script to import selected solutions
                                        Show-UDToast -Message "Solution import initiated" -Duration 3000 -MessageColor green
                                        Hide-UDModal
                                        Sync-UDElement -Id "dynSolutionsContent"
                                    } -ShowLoading
                                    
                                    New-UDButton -Text "Cancel" -OnClick {
                                        Hide-UDModal
                                    }
                                }
                            }
                        } -LoadingComponent {
                            New-UDProgress -Circular -Size small
                        }
                    } -FullWidth -MaxWidth "md" -Persistent
                } -ShowLoading
            }
            
            New-UDElement -Tag "br"
            
            New-UDGrid -Container -Content {
                New-UDGrid -Item -ExtraSmallSize 12 -MediumSize 4 -Content {
                    New-UDCard -Id "cardSourceEnvSolutions" -Title "Source Environment Solutions:" -Content {
                        New-UDDynamic -Id "dynSolExportProgress" -Content {
                            if ($Session:ExportingProject) {
                                New-UDStack -Direction column -Content {
                                    New-UDTypography -Text $Session:ExportStatus -Variant body1
                                    New-UDProgress -PercentComplete $Session:ExportProgress
                                }
                            }
                        }

                        New-UDStack -Direction row -Content {
                            New-UDDynamic -Id "dynSourceEnvSolutions" -Content {
                                # Fetch solutions from source environment
                                $envSolutions = Invoke-PSUScript -Name "Get-SourceEnvSolutions.ps1" `
                                    -EnvironmentUrl $Session:CurrentProjectData.SourcePowerPlatformEnvUrl `
                                    -TenantId $TenantId `
                                    -AppId $Session:CurrentProjectData.ClientId `
                                    -ClientSecret $Session:CurrentProjectData.ClientSecret `
                                    -Wait
                                
                                if ($envSolutions -and $envSolutions.Count -gt 0) {
                                    New-UDList -Id "lstSourceEnvSolutions" -Content {
                                        foreach ($sol in $envSolutions) {
                                            $subtitle = "v$($sol.Version) • $($sol.IsManaged) • $($sol.PublisherFriendlyName)"
                                            
                                            New-UDListItem -Label $sol.DisplayName -SubTitle $subtitle -SecondaryAction {
                                                New-UDIconButton -Icon (New-UDIcon -Icon download) -OnClick {
                                                    # Initialize progress tracking for export
                                                    $Session:ExportingProject = $true
                                                    $Session:ExportProgress = 0
                                                    $Session:ExportStatus = "Initializing export..."
                                                    $Session:ExportingSolutionName = $sol.SolutionName
                                                    Sync-UDElement -Id "dynSolExportProgress"
                                                    
                                                    $exportJob = Invoke-PSUScript -Name "Export-DataverseSolution.ps1" `
                                                        -SolutionName $sol.SolutionName `
                                                        -EnvironmentUrl $Session:CurrentProjectData.SourcePowerPlatformEnvUrl `
                                                        -TenantId $TenantId `
                                                        -AppId $appId `
                                                        -ClientSecret $clientSecret `
                                                        -ProjectName $decodedProjectName
                                                    
                                                    # Poll for progress updates
                                                    while ($exportJob.Status -eq 'Running' -or $exportJob.Status -eq 'Queued') {
                                                        $progress = Get-PSUCache -Key "ExportProgress_$($Session:ExportingSolutionName)"
                                                        $status = Get-PSUCache -Key "ExportStatus_$($Session:ExportingSolutionName)"
                                                        
                                                        if ($progress) {
                                                            $Session:ExportProgress = $progress
                                                        }
                                                        if ($status) {
                                                            $Session:ExportStatus = $status
                                                        }
                                                        
                                                        Sync-UDElement -Id "dynSolExportProgress"
                                                        Start-Sleep -Milliseconds 500
                                                        
                                                        # Refresh job status
                                                        $exportJob = Get-PSUJob -Id $exportJob.Id
                                                    }
                                                    
                                                    # Get final result
                                                    $pipelineOutput = Get-PSUJobPipelineOutput -Job $exportJob
                                                    $exportResult = if ($pipelineOutput -is [array]) { $pipelineOutput[-1] } else { $pipelineOutput }
                                                    
                                                    # Final progress update
                                                    $Session:ExportProgress = 100
                                                    $Session:ExportStatus = "Complete!"
                                                    Sync-UDElement -Id "dynSolExportProgress"
                                                    
                                                    Start-Sleep -Seconds 1
                                                    $Session:ExportingProject = $false
                                                    Sync-UDElement -Id "dynSolExportProgress"
                                                    
                                                    if ($exportResult -and $exportResult.Succeeded) {
                                                        Show-UDToast -Message $exportResult.Message -Duration 5000 -MessageColor green
                                                        Sync-UDElement -Id "dynRepoSolutions"
                                                    } elseif ($exportResult) {
                                                        Show-UDToast -Message $exportResult.Message -Duration 5000 -MessageColor red
                                                    } else {
                                                        Show-UDToast -Message "Export completed but result is unavailable." -Duration 5000 -MessageColor orange
                                                    }
                                                }
                                            }
                                        }
                                    }
                                } else {
                                    New-UDTypography -Text "No solutions found in source environment" -Variant body2
                                }
                            } -LoadingComponent {
                                New-UDTypography -Text "Fetching source environment solutions and their versions..." -Variant body2
                                New-UDProgress -Circular -Size small
                            }

                            New-UDButton -Id "btnRefreshSourceSolutions" -Text "Refresh" -Icon (New-UDIcon -Icon refresh) -OnClick {
                                Sync-UDElement -Id "dynSourceEnvSolutions"
                            }
                        }
                    }
                }

                New-UDGrid -Item -ExtraSmallSize 12 -MediumSize 4 -Content {
                    New-UDCard -Id "cardTargetEnvSolutions" -Title "Target Environment Solutions:" -Content {
                        New-UDStack -Direction row -Content {
                            New-UDDynamic -Id "dynTargetEnvSolutions" -Content {
                                # Fetch solutions from target environment
                                $targetSolutions = Invoke-PSUScript -Name "Get-SourceEnvSolutions.ps1" `
                                    -EnvironmentUrl $Session:CurrentProjectData.TargetPowerPlatformEnvUrl `
                                    -TenantId $TenantId `
                                    -AppId $Session:CurrentProjectData.ClientId `
                                    -ClientSecret $Session:CurrentProjectData.ClientSecret `
                                    -Wait
                                
                                if ($targetSolutions -and $targetSolutions.Count -gt 0) {
                                    New-UDList -Id "lstTargetEnvSolutions" -Content {
                                        foreach ($sol in $targetSolutions) {
                                            $subtitle = "v$($sol.Version) • $($sol.IsManaged) • $($sol.PublisherFriendlyName)"
                                            
                                            New-UDListItem -Label $sol.DisplayName -SubTitle $subtitle
                                        }
                                    }
                                } else {
                                    New-UDTypography -Text "No custom solutions found in target environment" -Variant body2
                                }
                            } -LoadingComponent {
                                New-UDTypography -Text "Fetching target environment solutions and their versions..." -Variant body2
                                New-UDProgress -Circular -Size small
                            }

                            New-UDButton -Id "btnRefreshTargetSolutions" -Text "Refresh" -Icon (New-UDIcon -Icon refresh) -OnClick {
                                Sync-UDElement -Id "dynTargetEnvSolutions"
                            }
                        }
                    }
                }

                New-UDGrid -Item -ExtraSmallSize 12 -MediumSize 4 -Content {
                    New-UDCard -Id "cardLocalSolutions" -Title "Solutions In Repository:" -Content {
                        New-UDStack -Direction row -Content {
                            New-UDDynamic -Id "dynRepoSolutions" -Content {
                                $repoSolutions = Invoke-PSUScript -Name "Get-RepositorySolutions.ps1" -ProjectName $Session:CurrentProjectName -Wait
                                    New-UDList -Id "lstRepoSolutions" -Content {
                                        foreach ($sol in $repoSolutions) {
                                            New-UDListItem -Label $sol.SolutionName -SubTitle "v$($sol.Version)" -SecondaryAction {
                                                New-UDIconButton -Id "btnDelete_$($sol.DisplayName)" -Icon (New-UDIcon -Icon trash) -OnClick {}
                                            }
                                        }
                                    }
                            } -LoadingComponent {
                                New-UDTypography -Text "Fetching all solutions in the current repository and their versions..." -Variant body2
                                New-UDProgress -Circular -Size small
                            }

                            New-UDButton -Id "btnRefreshRepoSolutions" -Text "Refresh" -Icon (New-UDIcon -Icon refresh) -OnClick {
                                Sync-UDElement -Id "dynRepoSolutions"
                            }
                        }
                    }
                }
            }
        } -LoadingComponent {
            New-UDTypography -Text "Fetching all Dataverse solutions and their versions..." -Variant body2
            New-UDProgress -Circular -Size small
        }
    }
)