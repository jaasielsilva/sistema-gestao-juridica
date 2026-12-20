# Camada da demonstracao sobre a imagem normal do frontend: ajusta o nginx para o Azure Container Apps.
# O compose local e o da VPS continuam usando frontend/nginx sem alteracao.
# syntax=docker/dockerfile:1
ARG BASE
FROM ${BASE}
# - API no app interno "gj-backend" (porta 80 do ingress interno; o Host precisa ser o nome do app)
# - o ingress termina o TLS, entao o protocolo visto pelo usuario e sempre https
# - IP real do cliente vem do X-Forwarded-For posto pelo ingress (vale para o limite de requisicoes)
RUN sed -i \
      -e 's#http://backend:8080#http://gj-backend#g' \
      -e 's#proxy_set_header Host $host;#proxy_set_header Host gj-backend;#g' \
      -e 's#proxy_set_header X-Forwarded-Proto $scheme;#proxy_set_header X-Forwarded-Proto https;#g' \
      /etc/nginx/snippets/locations.conf \
 && sed -i \
      -e '/server_name _;/a\    set_real_ip_from 10.0.0.0/8;\n    set_real_ip_from 100.64.0.0/10;\n    real_ip_header X-Forwarded-For;\n    real_ip_recursive on;' \
      /etc/nginx/conf.d/default.conf \
 && grep -q 'http://gj-backend' /etc/nginx/snippets/locations.conf \
 && grep -q 'real_ip_header' /etc/nginx/conf.d/default.conf
