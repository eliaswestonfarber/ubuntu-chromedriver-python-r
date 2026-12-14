# ubuntu-chromedriver-python-r
Ubuntu 24.04 LTS (noble) Docker image with:

- Google Chrome and the matching chromedriver (Chrome for Testing)
- Python 3.11 in the venv `/env`, with the modules in `requirements.txt`
- R with the packages in `packages.txt` (r2u binaries; `install2.R` builds whatever r2u lacks), compilers and Java
- git and openssh-client

The image is public: it contains no secrets and needs none to build.

**Non-root by default.** It runs as `app` (uid 10001), which owns `/env` and is in the `staff` group,
so it can add R packages to `/usr/local/lib/R/site-library`. Images built on this one switch to
`USER root` for apt and back to `USER app` at the end.

**Chrome without root.** Chrome's sandbox can't start as a non-root user in a container, so
`PAGEDOWN_CHROME` and `CHROMOTE_CHROME` point at `/usr/local/bin/chrome-no-sandbox`
(`google-chrome --no-sandbox`): `pagedown::chrome_print()` and chromote work with their defaults.
Selenium code passes `--no-sandbox` in its `ChromeOptions`.

Until 2026-12 the image was `jammy-chromedriver-python-r` on Ubuntu 22.04 (jammy), running as root.
The last image of that kind is tagged `eliaswf/jammy-chromedriver-python-r:latest` on Docker Hub.

# Docker Hub
[eliaswf/ubuntu-chromedriver-python-r](https://hub.docker.com/r/eliaswf/ubuntu-chromedriver-python-r)
(`latest`, plus a dated tag per publish, e.g. `noble-2026-12-14`).
