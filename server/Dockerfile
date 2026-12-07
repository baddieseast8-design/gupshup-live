FROM node:22-slim
WORKDIR /app
# build tools for better-sqlite3 when no prebuilt binary matches
RUN apt-get update && apt-get install -y --no-install-recommends python3 make g++ && rm -rf /var/lib/apt/lists/*
COPY package*.json ./
RUN npm ci --omit=dev
COPY src ./src
ENV NODE_ENV=production DATABASE_URL=/app/data.sqlite
EXPOSE 8080
CMD ["node", "src/index.js"]
