# Minimal base for per-project dev containers.
# Debian slim (glibc) rather than Alpine (musl): the VS Code server and many
# extensions ship glibc binaries, so Alpine causes more friction than it saves.
FROM docker.io/library/debian:trixie-slim

# The bare minimum for a usable shell + VS Code server.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates git curl sudo procps less openssh-client tar \
 && rm -rf /var/lib/apt/lists/*

# A non-root user whose UID matches yours on the host, so files created in
# /workspace are owned by you (used together with --userns=keep-id).
ARG USERNAME=dev
ARG UID=1000
RUN useradd -m -u "${UID}" -s /bin/bash "${USERNAME}" \
 && echo "${USERNAME} ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/${USERNAME}

USER ${USERNAME}
WORKDIR /workspace

# Keep the container alive so you (and VS Code) can attach to it.
CMD ["sleep", "infinity"]
