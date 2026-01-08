FROM mcr.microsoft.com/windows/servercore:ltsc2022

# Download NGINX for Windows (https://nginx.org/en/download.html) - latest version as of 24/12/25: 1.26.3 
RUN powershell -Command \
    $ProgressPreference = 'SilentlyContinue'; \
    Invoke-WebRequest -Uri 'http://nginx.org/download/nginx-1.26.3.zip' -OutFile nginx.zip; \
    Expand-Archive nginx.zip -DestinationPath C:\; \
    Remove-Item nginx.zip; \
    New-Item -ItemType Directory -Path C:\nginx-1.26.3\certs;

EXPOSE 80
EXPOSE 443

# Set working directory to nginx folder
WORKDIR C:\\nginx-1.26.3

# Run NGINX in the foreground with explicit config path - if "daamon on" then NGINX main service finishes instantly and container stops
CMD ["nginx.exe", "-c", "conf/nginx.conf", "-g", "daemon off;"]