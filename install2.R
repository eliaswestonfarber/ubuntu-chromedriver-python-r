pkg_list <- readLines("packages.txt")

# Remove any leading or trailing whitespace
pkg_list <- trimws(pkg_list)

# Remove any empty lines (if any)
pkg_list <- pkg_list[nzchar(pkg_list)]

# Whatever r2u/apt could not provide is installed from CRAN source. A failure is reported, not fatal:
# the build used to stop at library(cmdstanr) when cmdstanr (not on CRAN) failed to install.
install_if_not_present <- function(pkg) {
  if (requireNamespace(pkg, quietly = TRUE)) return(invisible(TRUE))
  ok <- tryCatch({
    if (pkg == "cmdstanr") {
      install.packages(pkg, repos = c("https://stan-dev.r-universe.dev", "https://cloud.r-project.org"))
      if (requireNamespace("cmdstanr", quietly = TRUE)) {
        cmdstanr::install_cmdstan(dir = "/opt", version = "2.35.0", cores = 2, overwrite = TRUE)
      }
    } else {
      install.packages(pkg, repos = "https://cloud.r-project.org", type = "source")
    }
    requireNamespace(pkg, quietly = TRUE)
  }, error = function(e) { message("install of ", pkg, " failed: ", conditionMessage(e)); FALSE })
  if (!isTRUE(ok)) message("NOT INSTALLED: ", pkg)
  invisible(ok)
}

invisible(lapply(pkg_list, install_if_not_present))
