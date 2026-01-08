New-PSUVariable -Name "git-pat" -Vault "Database" -Description "PAT for PSU to be able to push and pull from ADO repo" -Role @('Administrator') 
New-PSUVariable -Name "psuClientId" -Vault "Database" -Description "Client ID of PSU's App Registration" 
New-PSUVariable -Name "psuClientSecret" -Vault "Database" -Description "Secret of PSU's App Registration" 
New-PSUVariable -Name "tenantId" -Vault "Database"