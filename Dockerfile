# Build
FROM node:22-alpine AS builder
WORKDIR /usr/elastisys/app

# Copy package files
COPY app/package*.json ./
RUN npm ci --only=production

# Copy app files
COPY app/ .

FROM node:22-alpine
WORKDIR /usr/elastisys/app

# Copy production artifacts from builder
COPY --from=builder --chown=node:node /usr/elastisys/app .

# Run as non-root user
USER node

EXPOSE 3000

ENV NODE_ENV=production

CMD ["npm", "start"]
