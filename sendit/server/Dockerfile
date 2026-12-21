FROM node:24-bookworm-slim

LABEL org.opencontainers.image.source="https://github.com/26-27-SYP-3B/SendIt" \
      org.opencontainers.image.description="SendIt social and ride planning API"

WORKDIR /app
ENV NODE_ENV=production

COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

COPY index.js auth.js server.js store.js api.js ride_store.js ./
RUN mkdir /data && chown node:node /data

USER node
EXPOSE 3000
CMD ["node", "index.js"]
