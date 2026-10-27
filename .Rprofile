# .Rprofile — activates the project's renv library and picks a CRAN repo with prebuilt binaries where they exist
# (Posit Package Manager serves RHEL 8 binaries under the centos8 path; other systems get its source/binary default)
source("renv/activate.R")
options(repos = c(CRAN = if (file.exists("/etc/redhat-release") && grepl("release 8", readLines("/etc/redhat-release")[1]))
  "https://packagemanager.posit.co/cran/__linux__/centos8/latest" else "https://packagemanager.posit.co/cran/latest"))
