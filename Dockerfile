FROM devwithlando/php:8.3-apache-7

# Upgrade the base image packages and replace the preinstalled ImageMagick 6
# and the MariaDB client. Install image libraries (incl. AVIF via libheif),
# Ghostscript for PDF, the Oracle MySQL client and some CLI tools.
# The MariaDB client verifies the server certificate by default and fails
# against the self-signed one MySQL 8.0 generates.
# RPM-GPG-KEY-mysql-2025 is the same key as RPM-GPG-KEY-mysql-2023, but only
# this copy carries the extended expiry date.
RUN apt-get update -qq && \
    apt-get upgrade -y -qq && \
    apt-get purge -y -qq 'libmagickwand*' default-mysql-client 'mariadb-client*' && \
    apt-get autoremove -y -qq && \
    rm -rf /etc/ImageMagick-6 && \
    curl -fsSL https://repo.mysql.com/RPM-GPG-KEY-mysql-2025 | gpg --dearmor -o /usr/share/keyrings/mysql.gpg && \
    echo "deb [signed-by=/usr/share/keyrings/mysql.gpg] http://repo.mysql.com/apt/debian trixie mysql-8.4-lts" > /etc/apt/sources.list.d/mysql.list && \
    apt-get update -qq && \
    apt-get install -y -qq \
        libheif-dev libheif-plugin-aomenc libheif-plugin-dav1d \
        libjpeg-dev libpng-dev libwebp-dev \
        ghostscript \
        jpegoptim optipng pngquant webp \
        mysql-client \
        jq yq mycli sudo && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

# Build ImageMagick 7 from the latest release tag.
RUN git clone https://github.com/ImageMagick/ImageMagick.git /root/imagemagick && \
    cd /root/imagemagick && \
    git checkout -b latest "$(git describe --tags "$(git rev-list --tags --max-count=1)")" && \
    ./configure && \
    make && \
    make install && \
    ldconfig /usr/local/lib && \
    cd / && \
    rm -rf /root/imagemagick

# Build the PHP imagick extension against ImageMagick 7.
# Declared here, not at the top: a changed ARG invalidates the cache of every
# RUN after it, which would rebuild ImageMagick on each version bump.
ARG IMAGICK_VERSION=3.8.1
RUN curl -L "https://pecl.php.net/get/imagick-${IMAGICK_VERSION}.tgz" -o /root/imagick.tar.gz && \
    tar -xzf /root/imagick.tar.gz -C /root && \
    cd "/root/imagick-${IMAGICK_VERSION}" && \
    phpize && \
    ./configure && \
    make && \
    make install && \
    cd / && \
    rm -rf "/root/imagick-${IMAGICK_VERSION}" /root/imagick.tar.gz && \
    docker-php-ext-enable imagick

# Install copier 9.x via pipx, into a shared location so www-data can run it.
RUN apt-get update -qq && \
    apt-get install -y -qq python3 python3-venv python3-yaml pipx && \
    PIPX_HOME=/opt/pipx PIPX_BIN_DIR=/usr/local/bin pipx install 'copier>=9,<10' --force && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

# Enable password-less sudo for the default user.
RUN usermod -aG sudo www-data && \
    passwd -d www-data
