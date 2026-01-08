Set-PSUAuthenticationMethod -Type "Form" -ScriptBlock {
    param(
        [PSCredential]$Credential
    )

    #
    #   You can call whatever cmdlets you like to conduct authentication here.
    #   Just make sure to return the $Result with the Success property set to $true
    #

    New-PSUAuthenticationResult -ErrorMessage 'Bad username or password'
} 
Set-PSUAuthenticationMethod -Type "OpenIDConnect" -CallbackPath "/auth/signin-oidc" -ClientId "bd351aed-6bfb-4ef5-96e0-64d8659da6aa" -ClientSecret "9Zk8Q~t2Od-0zGVVIg5Ok1RJ_BzxEyXj5N6.1bjO" -Authority "https://login.microsoftonline.com/af3de6f8-2457-4c67-aeb7-4832f1fc83e5"