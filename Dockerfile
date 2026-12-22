FROM node:24-trixie-slim AS node

FROM php:8.5-cli

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        libzip-dev \
        libicu-dev \
        libpng-dev \
        libjpeg-dev \
        libfreetype6-dev \
        libwebp-dev \
        libonig-dev \
        libcurl4-openssl-dev \
        libxml2-dev \
        libffi-dev \
        unzip \
        git \
    && rm -rf /var/lib/apt/lists/*

COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm

ADD --chmod=0755 https://github.com/mlocati/docker-php-extension-installer/releases/latest/download/install-php-extensions /usr/local/bin/install-php-extensions

# redis stays pinned: the 6.4.0 configure prompts break the build (Cannot find php_phpser_api.h).
# exif is required by spatie/image.
RUN install-php-extensions redis-6.3.0 exif ffi gd intl pcntl zip opcache pdo_mysql

# Application PHP settings, including ffi.enable for the battle engine.
COPY docs/docker/php/php.ini /usr/local/etc/php/conf.d/99-custom.ini

COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

WORKDIR /app

COPY composer.json composer.lock ./
RUN composer install --no-dev --optimize-autoloader --no-interaction --no-scripts

COPY package.json package-lock.json ./
RUN npm ci

COPY . .

RUN composer dump-autoload --optimize --no-dev

# Vite inlines these into the client bundle, so they must be present at build time.
ARG VITE_APP_NAME
ARG VITE_APP_URL
ARG VITE_RECAPTCHA_KEY
ARG VITE_REVERB_APP_KEY
ARG VITE_REVERB_HOST
ARG VITE_REVERB_PORT
ARG VITE_REVERB_SCHEME

# Builds both the client assets and the SSR bundle.
RUN npm run build

EXPOSE 8080

CMD ["sh", "-c", "exec php artisan serve --host=0.0.0.0 --port=${PORT:-8080}"]
