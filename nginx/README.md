# About the `nginx/conf` and `nginx/html` folders

These folders are volume mounted (in read-only mode) ontop of the `C:/nginx-1.26.3/conf` and `C:/nginx-1.26.3/html` folders in the `nginx-windows-container` container during build. This means the container only has read access to them. This allows for editing of the NGINX configs locally/on the host.

If you are updating the package version of NGINX, download the windows package locally first and copy the contents of the `/conf` and `/html` folders into their respective folders in this repository, as later versions of NGINX may have different config schema.

EDITING ANY OF THESE FILES MAY RESULT IN UNEXPECTED BEHAVIOUR FROM THE NGINX SERVER