FROM node:26-bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive
ENV AGY_HOME=/home/agyuser
ENV WORKSPACE_DIR=/workspace

RUN apt-get update && apt-get install -y --no-install-recommends \
    bash \
    ca-certificates \
    curl \
    git \
    gnupg \
    jq \
    openssh-client \
    procps \
    python3 \
    python3-pip \
    python3-venv \
    sudo \
    unzip \
    && rm -rf /var/lib/apt/lists/*

RUN npm install -g npm@12 \
    && npm install -g @azure-devops/mcp

RUN pip3 install --no-cache-dir --break-system-packages mcp-server-git

RUN curl -fsSL https://antigravity.google/cli/install.sh | bash -s -- -d /usr/local/bin \
    && chmod +x /usr/local/bin/agy \
    && ln -s /usr/local/bin/agy /usr/local/bin/gemini \
    && agy --version || true

# Install Azure CLI and Azure DevOps extension required by pr-review skill
ENV AZURE_EXTENSION_DIR=/opt/azure-cli-extensions
RUN curl -sL https://aka.ms/InstallAzureCLIDeb | bash \
    && mkdir -p /opt/azure-cli-extensions \
    && chmod 777 /opt/azure-cli-extensions \
    && az extension add --name azure-devops

ENV PATH="/usr/local/bin:${AGY_HOME}/.local/bin:${PATH}"

RUN if id node >/dev/null 2>&1; then \
        usermod -l agyuser -d ${AGY_HOME} -m node && \
        groupmod -n agyuser node; \
    else \
        groupadd -g 1000 agyuser && \
        useradd -u 1000 -g agyuser -m -s /bin/bash agyuser; \
    fi \
    && mkdir -p ${WORKSPACE_DIR} \
    && mkdir -p ${AGY_HOME}/.gemini/config/skills \
    && mkdir -p ${AGY_HOME}/.gemini/antigravity-cli \
    && mkdir -p ${AGY_HOME}/.config \
    && echo '{"modelProvider":"gemini","permissions":{"allow":["read_file(*)","view_file(*)","list_directory(*)","file_search(*)","grep_search(*)","run_command(*)"]}}' > ${AGY_HOME}/.gemini/antigravity-cli/settings.json \
    && chown -R agyuser:agyuser ${AGY_HOME} ${WORKSPACE_DIR}

COPY bin/review-pr /usr/local/bin/review-pr
COPY bin/format-review-stream.mjs /usr/local/bin/format-review-stream.mjs

RUN chmod +x /usr/local/bin/review-pr /usr/local/bin/format-review-stream.mjs

WORKDIR ${WORKSPACE_DIR}

USER agyuser

# Install pr-review skill via agentplugins, pre-build its review-tool CLI, and ensure agy discovery paths are linked
RUN npx --yes @agentplugins/cli add thruput-io/agents \
    && for dir in ${AGY_HOME}/.agents/skills/pr-review ${AGY_HOME}/.agents/plugins/thruput/skills/pr-review; do \
         if [ -f "$dir/package.json" ] && [ ! -f "$dir/dist/bin/review-tool.mjs" ]; then \
           (cd "$dir" && npm ci && npm run codegen && npm run build); \
         fi; \
       done \
    && cp -ru ${AGY_HOME}/.agents/skills/* ${AGY_HOME}/.gemini/config/skills/ 2>/dev/null || true

ENTRYPOINT ["/usr/local/bin/review-pr"]
