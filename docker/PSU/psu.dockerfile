FROM ironmansoftware/universal:5.6.12-lts-windowsservercore-ltsc2022

# Update root certificates FIRST for SSL/TLS trust - v2026-01-06
RUN certutil -generateSSTFromWU C:\roots.sst && \
    pwsh -Command "Import-Certificate -FilePath C:\roots.sst -CertStoreLocation Cert:\LocalMachine\Root" && \
    del C:\roots.sst

COPY certs/mojrootcert.cer C:/mojrootcert.cer

RUN pwsh -Command "Import-Certificate -FilePath C:\mojrootcert.cer -CertStoreLocation Cert:\LocalMachine\Root"

RUN pwsh -Command " \
    Set-ExecutionPolicy -ExecutionPolicy Unrestricted -Scope LocalMachine -ErrorAction SilentlyContinue; \
    Set-PSRepository -Name PSGallery -InstallationPolicy Trusted; \
    Install-Module PowerShellGet -Force -AllowClobber -Scope AllUsers; \
    Install-Module Az -Force -Scope AllUsers -AllowClobber; \
    Install-Module Microsoft.PowerPlatform.DevOps -Force -Scope AllUsers"

RUN pwsh -Command "Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' -Name 'LongPathsEnabled' -Value 1"

RUN pwsh -Command "$moduleName = 'Microsoft.Xrm.Tooling.ConfigurationMigration'; \
    $moduleVersion = '1.0.0.64'; \
    Install-Module -Name $moduleName -MinimumVersion $moduleVersion -Force -Scope AllUsers"

RUN pwsh -Command "$moduleName = 'Microsoft.Xrm.Data.Powershell'; \
    $moduleVersion = '2.8.21'; \
    Install-Module -Name $moduleName -MinimumVersion $moduleVersion -Scope AllUsers -Force"

RUN pwsh -Command "$moduleName = 'Microsoft.PowerApps.Administration.PowerShell'; \
    $moduleVersion = '2.0.194'; \
    Install-Module -Name $moduleName -MinimumVersion $moduleVersion -Scope AllUsers -Force"

RUN pwsh -Command "$moduleName = 'Microsoft.PowerApps.Checker.PowerShell'; \
    $moduleVersion = '1.0.29'; \
    Install-Module -Name $moduleName -MinimumVersion $moduleVersion -Scope AllUsers -Force"

# Install Chocolatey
RUN pwsh -Command " \
    Set-ExecutionPolicy Bypass -Scope Process -Force; \
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072; \
    Invoke-Expression ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))"

RUN choco upgrade chocolatey git.install nodejs-lts azure-cli dotnet-sdk -y

RUN pwsh -Command "mkdir C:/ppdo/projects"

# Install Power Platform CLI (PAC) via MSI
RUN pwsh -Command "$ProgressPreference = 'SilentlyContinue'; \
    Invoke-WebRequest -Uri 'https://aka.ms/PowerAppsCLI' -OutFile 'C:\pac-cli.msi'; \
    Start-Process msiexec.exe -Wait -ArgumentList '/I', 'C:\pac-cli.msi', '/quiet', '/norestart'; \
    Remove-Item 'C:\pac-cli.msi'"

# Install PAC CLI components
RUN pwsh -Command "pac install latest"

# Copy PPDO template files into container
COPY ppdoProjectTemplate C:/ppdo-template/

EXPOSE 5000