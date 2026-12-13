FROM dart:stable AS benchmark

ARG TARGETARCH

# Install pinned oha for HTTP benchmarks, procps for server cleanup,
# and C toolchain required by native_toolchain_c (sqlite3/loxia ORM build).
RUN apt-get update && apt-get install -y --no-install-recommends \
        curl \
        ca-certificates \
        procps \
        build-essential \
        clang \
    && arch="${TARGETARCH:-amd64}" \
    && case "$arch" in \
        amd64) oha_asset="oha-linux-amd64" ;; \
        arm64) oha_asset="oha-linux-arm64" ;; \
        *) echo "Unsupported TARGETARCH: $arch" >&2; exit 1 ;; \
       esac \
    && curl -fsSL "https://github.com/hatoo/oha/releases/download/v1.13.0/${oha_asset}" -o /usr/local/bin/oha \
    && chmod +x /usr/local/bin/oha \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY pubspec.* ./
RUN dart pub get

COPY . .
RUN dart pub get --offline
RUN dart test
RUN dart run

FROM node:22-slim AS build_docs

WORKDIR /app/docs

COPY docs/package.json docs/package-lock.json* ./
RUN npm install

COPY docs/ ./
COPY --from=benchmark /app/docs/data ./data

RUN npm run docs:build

FROM nginx:alpine

COPY docs/nginx.conf /etc/nginx/nginx.conf
COPY --from=build_docs /app/docs/.vitepress/dist /usr/share/nginx/html

EXPOSE 80

CMD ["nginx", "-g", "daemon off;"]
