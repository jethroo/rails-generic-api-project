FROM mcr.microsoft.com/devcontainers/javascript-node:22

# System deps for compiling Ruby (via ruby-build) and common Rails gems.
# libpq-dev is needed to build the `pg` gem used by the Rails apps here.
RUN apt-get update && export DEBIAN_FRONTEND=noninteractive \
    && apt-get install -y --no-install-recommends \
        autoconf bison build-essential \
        libssl-dev libyaml-dev libreadline-dev zlib1g-dev \
        libncurses-dev libffi-dev libgdbm-dev libdb-dev \
        libpq-dev \
        git curl ca-certificates \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

# Install rbenv + ruby-build for the non-root 'node' user so multiple
# Ruby versions can coexist (rbenv install <version>).
USER node

ENV RBENV_ROOT=/home/node/.rbenv
ENV PATH=${RBENV_ROOT}/bin:${RBENV_ROOT}/shims:${PATH}

RUN git clone --depth 1 https://github.com/rbenv/rbenv.git ${RBENV_ROOT} \
    && git clone --depth 1 https://github.com/rbenv/ruby-build.git ${RBENV_ROOT}/plugins/ruby-build \
    && printf '\nexport RBENV_ROOT="$HOME/.rbenv"\nexport PATH="$RBENV_ROOT/bin:$RBENV_ROOT/shims:$PATH"\neval "$(rbenv init - bash)"\n' >> ~/.bashrc

USER root

RUN printf '%s\n' \
    'export RBENV_ROOT=/home/node/.rbenv' \
    'export PATH="$RBENV_ROOT/bin:$RBENV_ROOT/shims:$PATH"' \
    > /etc/profile.d/rbenv.sh

USER node

# Default Ruby version (matches the workspace-root .ruby-version).
ARG RUBY_VERSION=3.3.14
RUN rbenv install ${RUBY_VERSION} \
    && rbenv global ${RUBY_VERSION} \
    && gem install bundler rails --no-document \
    && rbenv rehash

RUN npm install -g @anthropic-ai/claude-code@latest
