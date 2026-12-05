FROM rust:1 AS build
WORKDIR /app
# Les dépendances sont compilées dans une couche à part pour accélérer les rebuilds.
COPY Cargo.toml Cargo.lock ./
RUN mkdir src && echo "fn main() {}" > src/main.rs && cargo build --release && rm -rf src
COPY src ./src
RUN touch src/main.rs && cargo build --release

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/*
COPY --from=build /app/target/release/ripo-backend /usr/local/bin/ripo-backend
ENV PORT=8080 RIPO_DATA=/data/data.json
VOLUME /data
EXPOSE 8080
CMD ["ripo-backend"]
