FROM ghcr.io/ptero-eggs/steamcmd:proton

USER root

RUN apt-get update \
 && apt-get install -y --no-install-recommends unzip \
 && rm -rf /var/lib/apt/lists/*

COPY --chown=container:container scripts/ /opt/palworld/
RUN chmod +x /opt/palworld/*.sh

WORKDIR /home/container
USER container
ENTRYPOINT ["/usr/bin/tini", "-g", "--", "/opt/palworld/entrypoint.sh"]
