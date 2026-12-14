# ubuntu-chromedriver-python-r: Ubuntu 24.04 LTS + Google Chrome with the matching chromedriver +
# Python 3.11 venv (/env) + R with the packages in packages.txt (r2u binaries). Public image: it must
# never contain secrets and needs none to build.
#
# Runs as the non-root user `app` (uid 10001, groups app and staff), which owns the venv /env and can
# add packages to R's site library (/usr/local/lib/R/site-library, root:staff). Images built FROM this
# one switch to USER root for apt and back to USER app at the end.
#
# Chrome: the sandbox can't start as a non-root user in a container, so PAGEDOWN_CHROME and
# CHROMOTE_CHROME point at /usr/local/bin/chrome-no-sandbox (google-chrome --no-sandbox), and
# pagedown::chrome_print() / chromote work with their defaults. Selenium callers pass --no-sandbox
# in their ChromeOptions as usual.
#
# Security hardening (2026-12): noble instead of jammy, a full apt upgrade, --no-install-recommends,
# apt lists removed, no python3-launchpadlib/software-properties-common (repositories are written by
# hand with their keys), chromedriver from Chrome for Testing matched to the installed Chrome (the
# LATEST_RELEASE_114 endpoint pinned a driver that no longer matched Chrome), current Python pins.
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# Build inputs only (the old `ADD . /` also copied the Dockerfile, README and .git into /).
COPY packages.txt install2.R requirements.txt /

# Base tools, the security upgrade, Google Chrome and its matching chromedriver.
RUN apt-get update && \
    apt-get upgrade -y && \
    apt-get install -y --no-install-recommends ca-certificates curl wget unzip gnupg lsb-release git openssh-client && \
    useradd --create-home --uid 10001 --user-group --groups staff --shell /bin/bash app && \
    wget -q https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb && \
    apt-get install -y --no-install-recommends ./google-chrome-stable_current_amd64.deb && \
    rm google-chrome-stable_current_amd64.deb && \
    CHROME_VERSION=$(google-chrome --version | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+') && \
    CHROME_BUILD=${CHROME_VERSION%.*} && \
    DRIVER_VERSION=$(curl -fsS "https://googlechromelabs.github.io/chrome-for-testing/LATEST_RELEASE_${CHROME_BUILD}") && \
    wget -q "https://storage.googleapis.com/chrome-for-testing-public/${DRIVER_VERSION}/linux64/chromedriver-linux64.zip" && \
    unzip -q chromedriver-linux64.zip && \
    install -m 0755 chromedriver-linux64/chromedriver /usr/bin/chromedriver && \
    rm -rf chromedriver-linux64 chromedriver-linux64.zip && \
    echo "Chrome ${CHROME_VERSION}, chromedriver $(chromedriver --version)" && \
    printf '#!/bin/sh\nexec /usr/bin/google-chrome --no-sandbox "$@"\n' > /usr/local/bin/chrome-no-sandbox && \
    chmod 0755 /usr/local/bin/chrome-no-sandbox && \
    rm -rf /var/lib/apt/lists/*

# Python 3.11 (noble ships 3.12) from the deadsnakes PPA, key pinned by fingerprint, in the venv /env.
RUN install -d -m 0755 /etc/apt/keyrings && \
    curl -fsS "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0xF23C5A6CF475977595C89F51BA6932366A755776" \
        | gpg --dearmor -o /etc/apt/keyrings/deadsnakes.gpg && \
    gpg --show-keys --with-colons /etc/apt/keyrings/deadsnakes.gpg | grep -q '^fpr:::::::::F23C5A6CF475977595C89F51BA6932366A755776:' && \
    echo "deb [signed-by=/etc/apt/keyrings/deadsnakes.gpg] https://ppa.launchpadcontent.net/deadsnakes/ppa/ubuntu $(lsb_release -cs) main" \
        > /etc/apt/sources.list.d/deadsnakes.list && \
    apt-get update && \
    apt-get install -y --no-install-recommends python3.11 python3.11-venv && \
    rm -rf /var/lib/apt/lists/* && \
    install -d -o app -g app -m 0755 /env

# The venv is created and filled as `app`, so app owns it without a chown layer copying every file.
USER app
RUN python3.11 -m venv /env && \
    . /env/bin/activate && \
    python -m pip install --no-cache-dir --upgrade pip setuptools wheel && \
    python -m pip install --no-cache-dir -r /requirements.txt && \
    python -m pip check
USER root

# R from CRAN's Ubuntu repository; Java for rJava (qdap/venneuler) and staplr (pdftk).
RUN apt-get update && \
    apt-get install -y --no-install-recommends default-jre default-jdk && \
    curl -fsS https://cloud.r-project.org/bin/linux/ubuntu/marutter_pubkey.asc \
        > /etc/apt/trusted.gpg.d/cran_ubuntu_key.asc && \
    echo "deb https://cloud.r-project.org/bin/linux/ubuntu $(lsb_release -cs)-cran40/" \
        > /etc/apt/sources.list.d/cran-r.list && \
    apt-get update && \
    apt-get install -y --no-install-recommends r-base && \
    rm -rf /var/lib/apt/lists/*

# R packages via r2u (https://eddelbuettel.github.io/r2u/), which serves CRAN packages as pre-built
# debs aligned with the installed R version (pinned above the Ubuntu archive). A package r2u lacks
# falls back to Ubuntu's own r-cran-* (r2u noble has no r-cran-jquerylib, for one), and install2.R
# installs from source whatever is still missing. build-essential/r-base-dev/gfortran stay in the
# image (with their recommends): the METRC packages and mice are installed from source at run time.
RUN curl -fsS https://eddelbuettel.github.io/r2u/assets/dirk_eddelbuettel_key.asc \
        > /etc/apt/trusted.gpg.d/cranapt_key.asc && \
    echo "deb [arch=amd64] https://r2u.stat.illinois.edu/ubuntu $(lsb_release -cs) main" \
        > /etc/apt/sources.list.d/cranapt.list && \
    printf 'Package: *\nPin: release o=CRAN-Apt Project\nPin-Priority: 700\n\nPackage: *\nPin: release l=CRAN-Apt Project\nPin-Priority: 700\n' \
        > /etc/apt/preferences.d/99cranapt && \
    apt-get update && \
    apt-get install -y build-essential r-base-dev gfortran libblas-dev liblapack-dev zlib1g-dev && \
    for pkg in $(awk 'NF { print "r-cran-" tolower($1) }' /packages.txt); do \
        apt-get install -y --no-install-recommends "$pkg" || echo "Failed to install $pkg"; \
    done && \
    Rscript --vanilla /install2.R && \
    apt-get upgrade -y && \
    chown root:staff /usr/local/lib/R/site-library && chmod 2775 /usr/local/lib/R/site-library && \
    rm -rf /var/lib/apt/lists/* /tmp/*

ENV PAGEDOWN_CHROME=/usr/local/bin/chrome-no-sandbox \
    CHROMOTE_CHROME=/usr/local/bin/chrome-no-sandbox \
    HOME=/home/app
USER app
WORKDIR /home/app
