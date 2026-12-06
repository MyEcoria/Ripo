# Même base Debian pour la compilation et l'exécution : la version de glibc doit correspondre.
FROM rust:1-bookworm AS build
WORKDIR /app
# Les dépendances sont compilées dans une couche à part pour accélérer les rebuilds.
COPY Cargo.toml Cargo.lock ./
RUN mkdir src && echo "fn main() {}" > src/main.rs && cargo build --release && rm -rf src
COPY src ./src
RUN touch src/main.rs && cargo build --release

FROM debian:bookworm-slim
# Les certificats viennent de l'étage de build : pas de apt-get, donc pas de paquet non épinglé.
COPY --from=build /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY --from=build /app/target/release/ripo-backend /usr/local/bin/ripo-backend
# Compte sans privilèges ; /data lui appartient pour que le volume en hérite.
RUN useradd --system --uid 10001 --no-create-home --shell /usr/sbin/nologin ripo \
    && mkdir /data && chown ripo:ripo /data
ENV PORT=8080 RIPO_DATA=/data/data.json
VOLUME /data
EXPOSE 8080
USER ripo
# Sonde sans curl : requête HTTP minimale sur /api/health via le /dev/tcp de bash.
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD ["bash", "-c", "exec 3<>/dev/tcp/127.0.0.1/${PORT}; printf 'GET /api/health HTTP/1.0\\r\\n\\r\\n' >&3; head -n1 <&3 | grep -q ' 200 '"]
CMD ["ripo-backend"]
