FROM node:22-alpine AS tests
WORKDIR /game
COPY . .
RUN npm test
FROM nginx:alpine
COPY --from=tests /game/index.html /game/style.css /game/core.js /game/game.js /usr/share/nginx/html/
RUN sed -i 's/listen       80;/listen       8080;/' /etc/nginx/conf.d/default.conf && sed -i 's/listen  \[::\]:80;/listen  [::]:8080;/' /etc/nginx/conf.d/default.conf
EXPOSE 8080
