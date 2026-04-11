#!/bin/bash
# ==============================================================================
# PROJECT:   traffik-setup
# FILE:      setup.sh
# PATH:      /setup.sh
# AUTHOR:    Peter A. Aldrich Jr.
# DATE:      2026
# ------------------------------------------------------------------------------
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
# ==============================================================================

# Traefik Setup Script for Ubuntu 24.04
# Works with Cloudflare Tunnel
# Domain: infrabrew.com
# Server: 192.168.0.144

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${GREEN}==========================================${NC}"
echo -e "${GREEN}Traefik Setup for infrabrew.com${NC}"
echo -e "${GREEN}With Cloudflare Tunnel Support${NC}"
echo -e "${GREEN}==========================================${NC}"

TRAEFIK_DIR="/opt/traefik"

# Check if running as root or with sudo
if [ "$EUID" -ne 0 ]; then
    echo -e "${RED}Please run with sudo${NC}"
    exit 1
fi

# Create directory structure
echo -e "\n${YELLOW}[1/7] Creating directory structure...${NC}"
mkdir -p $TRAEFIK_DIR/{config,certs,logs}
cd $TRAEFIK_DIR

# Generate self-signed certificate for internal HTTPS
echo -e "\n${YELLOW}[2/7] Generating self-signed certificate for internal access...${NC}"
openssl req -x509 -nodes -days 3650 -newkey rsa:2048 \
    -keyout certs/key.pem \
    -out certs/cert.pem \
    -subj "/CN=*.infrabrew.com" \
    -addext "subjectAltName=DNS:*.infrabrew.com,DNS:infrabrew.com" 2>/dev/null
chmod 600 certs/key.pem

# Generate dashboard password
echo -e "\n${YELLOW}[3/7] Generating dashboard credentials...${NC}"
DASHBOARD_PASS=$(openssl rand -base64 12)
HASHED_PASS=$(echo "$DASHBOARD_PASS" | openssl passwd -apr1 -stdin)
ESCAPED_HASH=$(echo "$HASHED_PASS" | sed 's/\$/\$\$/g')

echo ""
echo -e "${GREEN}==========================================${NC}"
echo -e "${GREEN}SAVE THESE CREDENTIALS!${NC}"
echo -e "${GREEN}==========================================${NC}"
echo -e "Dashboard URL: ${YELLOW}http://192.168.0.144:8080${NC}"
echo -e "Username: ${YELLOW}admin${NC}"
echo -e "Password: ${YELLOW}$DASHBOARD_PASS${NC}"
echo -e "${GREEN}==========================================${NC}"
echo ""

# Create traefik.yml
echo -e "${YELLOW}[4/7] Creating Traefik configuration...${NC}"
cat > traefik.yml << 'EOF'
api:
  dashboard: true
  insecure: true

entryPoints:
  web:
    address: ":80"
  websecure:
    address: ":443"

providers:
  docker:
    endpoint: "unix:///var/run/docker.sock"
    exposedByDefault: false
    network: traefik-proxy
  file:
    directory: /config
    watch: true

tls:
  stores:
    default:
      defaultCertificate:
        certFile: /certs/cert.pem
        keyFile: /certs/key.pem

log:
  level: INFO
EOF

# Create Omada configuration
echo -e "${YELLOW}[5/7] Creating Omada routing configuration...${NC}"
cat > config/omada.yml << 'EOF'
http:
  routers:
    omada-external:
      entryPoints:
        - web
      rule: "Host(`omada.infrabrew.com`)"
      service: omada

    omada-internal:
      entryPoints:
        - websecure
      rule: "Host(`omada.infrabrew.com`)"
      service: omada
      tls: {}

  services:
    omada:
      loadBalancer:
        servers:
          - url: "https://192.168.0.144:8043"
        serversTransport: omada-transport

  serversTransports:
    omada-transport:
      insecureSkipVerify: true
EOF

# Create template for adding services
echo -e "${YELLOW}[6/7] Creating service template...${NC}"
cat > config/_template.yml.example << 'EOF'
# Template for adding new services
# Copy this file and rename to yourservice.yml

# http:
#   routers:
#     yourservice-external:
#       entryPoints:
#         - web
#       rule: "Host(`yourservice.infrabrew.com`)"
#       service: yourservice
#
#     yourservice-internal:
#       entryPoints:
#         - websecure
#       rule: "Host(`yourservice.infrabrew.com`)"
#       service: yourservice
#       tls: {}
#
#   services:
#     yourservice:
#       loadBalancer:
#         servers:
#           - url: "http://192.168.0.144:PORT"
EOF

# Create docker-compose.yml
echo -e "${YELLOW}[7/7] Creating docker-compose.yml...${NC}"
cat > docker-compose.yml << EOF
version: "3.8"

services:
  traefik:
    image: traefik:v3.0
    container_name: traefik
    restart: unless-stopped
    security_opt:
      - no-new-privileges:true
    ports:
      - "80:80"
      - "443:443"
      - "8080:8080"
    volumes:
      - /etc/localtime:/etc/localtime:ro
      - /var/run/docker.sock:/var/run/docker.sock:ro
      - ./traefik.yml:/traefik.yml:ro
      - ./config:/config:ro
      - ./certs:/certs:ro
    networks:
      - traefik-proxy

networks:
  traefik-proxy:
    name: traefik-proxy
    driver: bridge
EOF

# Start Traefik
echo -e "\n${GREEN}Starting Traefik...${NC}"
docker compose up -d

# Wait for container to start
sleep 3

# Check if running
if docker ps | grep -q traefik; then
    echo -e "\n${GREEN}==========================================${NC}"
    echo -e "${GREEN}SUCCESS! Traefik is running!${NC}"
    echo -e "${GREEN}==========================================${NC}"
else
    echo -e "\n${RED}ERROR: Traefik failed to start${NC}"
    echo "Check logs with: docker logs traefik"
    exit 1
fi

echo ""
echo -e "${YELLOW}CLOUDFLARE TUNNEL CONFIGURATION:${NC}"
echo "Point your tunnel to this server:"
echo ""
echo "  Service: http://192.168.0.144:80"
echo ""
echo "Add public hostnames in Cloudflare dashboard:"
echo "  - omada.infrabrew.com → http://192.168.0.144:80"
echo "  - (add more as needed)"
echo ""
echo -e "${YELLOW}INTERNAL ACCESS:${NC}"
echo "Add to your local DNS or /etc/hosts:"
echo "  192.168.0.144 omada.infrabrew.com traefik.infrabrew.com"
echo ""
echo "Then access internally via:"
echo "  - https://omada.infrabrew.com (self-signed cert warning)"
echo "  - http://192.168.0.144:8080 (Traefik dashboard)"
echo ""
echo -e "${YELLOW}USEFUL COMMANDS:${NC}"
echo "  View logs:     docker logs -f traefik"
echo "  Restart:       cd /opt/traefik && docker compose restart"
echo "  Add service:   Edit files in /opt/traefik/config/"
echo ""
echo -e "${GREEN}==========================================${NC}"

# ------------------------------------------------------------------------------
# END OF FILE: setup.sh
# REPO PATH:   /traffik-setup/setup.sh
# (c) 2026 traffik-setup | Apache 2.0 License
# ------------------------------------------------------------------------------
