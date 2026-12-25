FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979

RUN apt-get update \
  && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends corosync-qnetd \
  && rm -rf /var/lib/apt/lists/*

EXPOSE 5403/tcp

CMD ["sh", "-c", "if [ ! -f /etc/corosync/qnetd/nssdb/cert9.db ]; then corosync-qnetd-certutil -i; fi && exec corosync-qnetd -f"]
