# Useful Commands
## Docker

### Create an image from a Dockerfile
```pwsh
# docker compose (if using build setting)
docker compose build <serviceName> # you can get service names from the compose file

# standalone container (not part of compose group)
docker build -t <imageName:tag>
```

### Create a container from an image
```pwsh
# docker compose
docker compose up -d

# standalone container (not part of compose group)
docker run --name <containerName> -itd -p <hostPort:containerPort> <imageName>
```

### Get all images 
```pwsh
docker images

# Get all images in the compose group 
docker compose images
```

### Get all containers 
```pwsh
# Get all running containers
docker ps

# Get all containers
docker ps -a

# Get all running containers in the compose group 
docker compose ps

# Get all containers in the compose group 
docker compose ps -a
```

### Stop a container 
```pwsh
docker container stop <containerName>

# Stops all containers in the compose group 
docker compose stop
```

### Start a container 
```pwsh
docker container start <containerName> #TODO: check

# Starts all containers in the compose group 
docker compose start
```

### Destory a container 
```pwsh
docker container down <containerName> #TODO: check

# Destroys all containers in the compose group 
docker compose down
```

### Get logs of a container 
```pwsh
docker logs <containerName>
```

### Get NGINX error logs from the container
```pwsh
docker exec <nginxContainerName> powershell "Get-Content <pathToNginxFolder>\logs\error.log -Tail 20"
```

### Check where a redirect is sending requests
Used to check if HTTP -> HTTPS
```pwsh
docker exec <nginxContainerName> powershell "(Invoke-WebRequest -Uri 'URI' -MaximumRedirection 0 -UseBasicParsing -ErrorAction SilentlyContinue).Headers.Location"
```

### Check where a redirect is sending requests
Create a PAC AUTH profile
```pwsh
pac auth create --applicationId <app-id> --clientSecret <secret> --tenant <tenant-id>
```