FROM ghcr.io/actions/actions-runner:2.338.2@sha256:6d0b2d80d80f143f77dcb676e50920100bbb547e39e883454d57f45ab8c31300

USER 0

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl gnupg jq lsb-release openssl unzip \
 && install -d -m 0755 /etc/apt/keyrings \
 && curl -fsSL https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor -o /etc/apt/keyrings/microsoft.gpg \
 && echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/microsoft.gpg] https://packages.microsoft.com/repos/azure-cli/ $(lsb_release -cs) main" \
      > /etc/apt/sources.list.d/azure-cli.list \
 && apt-get update \
 && apt-get install -y --no-install-recommends azure-cli \
<<<<<<< HEAD
 && rm -rf /var/lib/apt/lists/* \
 && rm -rf /home/runner/externals/node*/lib/node_modules \
           /home/runner/externals/node*/bin/npm \
           /home/runner/externals/node*/bin/npx \
           /home/runner/externals/node*/bin/corepack
=======
 && rm -rf /var/lib/apt/lists/*
>>>>>>> 3576dde3b4799b48b80cc7bfd0b854521d070317

COPY --chmod=0755 entrypoint.sh /home/runner/entrypoint-xyz.sh

USER 1001
WORKDIR /home/runner
HEALTHCHECK NONE
ENTRYPOINT ["/home/runner/entrypoint-xyz.sh"]
