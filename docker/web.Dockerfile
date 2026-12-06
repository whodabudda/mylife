# syntax=docker/dockerfile:1
# mylife web container, development env, for the Docker test on this VM.
# Build from repo root:  docker compose -f docker/compose.yml build
FROM node:24-slim AS node

FROM ruby:3.2.6-slim

RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y \
      build-essential git default-libmysqlclient-dev default-mysql-client pkg-config curl && \
    rm -rf /var/lib/apt/lists/*

# Node + yarn classic (matches host: node 24, yarn 1.22.22)
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm && \
    npm install -g yarn@1.22.22

ENV RAILS_ENV=development \
    HTTP_PORT=3000 \
    BUNDLE_PATH=/usr/local/bundle

WORKDIR /rails

RUN gem install bundler -v 4.0.3
COPY Gemfile Gemfile.lock ./
RUN bundle install --jobs 4

COPY package.json yarn.lock ./
RUN yarn install --frozen-lockfile

COPY . .
RUN yarn build && bin/rails dartsass:build && \
    mkdir -p app/assets/images/tmp tmp/pids log

EXPOSE 3000
ENTRYPOINT ["docker/entrypoint.sh"]
CMD ["bin/rails", "server"]
