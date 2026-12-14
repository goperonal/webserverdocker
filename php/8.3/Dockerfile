FROM php:8.3-fpm-alpine

ARG PUID=1001
ARG PGID=33
ARG USERNAME=appuser

RUN apk add --no-cache \
    bash curl git unzip zip libzip-dev libpng-dev libjpeg-turbo-dev \
    libwebp-dev freetype-dev icu-dev oniguruma-dev linux-headers $PHPIZE_DEPS

RUN docker-php-ext-configure gd --with-freetype --with-jpeg --with-webp \
    && docker-php-ext-install -j$(nproc) \
        pdo pdo_mysql mysqli gd zip bcmath intl mbstring opcache exif pcntl

RUN pecl install redis && docker-php-ext-enable redis

COPY --from=composer:latest /usr/bin/composer /usr/bin/composer
ADD https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar /usr/local/bin/wp
RUN chmod +x /usr/local/bin/wp
WORKDIR /var/www
RUN adduser -u ${PUID} -G www-data -s /bin/bash -D ${USERNAME} && deluser www 2>/dev/null || true
USER ${USERNAME}
EXPOSE 9000
CMD ["php-fpm"]
