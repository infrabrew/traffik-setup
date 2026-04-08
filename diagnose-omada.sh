#!/bin/bash
# Omada Container Diagnostic Script
# Run with: sudo bash diagnose-omada.sh

echo "============================================"
echo "OMADA CONTAINER DIAGNOSTICS"
echo "============================================"
echo ""

# Find Omada container
OMADA_CONTAINER=$(docker ps -a --filter "ancestor=mbentley/omada-controller" --format "{{.ID}}" | head -1)
if [ -z "$OMADA_CONTAINER" ]; then
    OMADA_CONTAINER=$(docker ps -a --filter "name=omada" --format "{{.ID}}" | head -1)
fi

echo "=== Container ID: $OMADA_CONTAINER ==="
echo ""

echo "=== CONTAINER STATUS ==="
docker ps -a --filter "id=$OMADA_CONTAINER" --format "table {{.ID}}\t{{.Status}}\t{{.Ports}}"
echo ""

echo "=== CONTAINER LOGS (last 50 lines) ==="
docker logs "$OMADA_CONTAINER" --tail 50 2>&1
echo ""

echo "=== RESTART COUNT ==="
docker inspect "$OMADA_CONTAINER" --format '{{.RestartCount}}' 2>/dev/null
echo ""

echo "=== PORT BINDINGS ==="
docker port "$OMADA_CONTAINER" 2>/dev/null
echo ""

echo "=== LISTENING PORTS ON HOST ==="
netstat -tlnp 2>/dev/null | grep -E ':(80|443|8080|8043|8088|27001|27002|29810|29811|29812|29813|29814)' || ss -tlnp | grep -E ':(80|443|8080|8043|8088|27001|27002|29810|29811|29812|29813|29814)'
echo ""

echo "=== MEMORY USAGE ==="
free -h
echo ""

echo "=== DISK SPACE ==="
df -h / /opt 2>/dev/null | head -5
echo ""

echo "=== DOCKER COMPOSE FILE (if exists) ==="
if [ -f /opt/omada/docker-compose.yml ]; then
    cat /opt/omada/docker-compose.yml
elif [ -f /opt/omada-controller/docker-compose.yml ]; then
    cat /opt/omada-controller/docker-compose.yml
else
    echo "No docker-compose.yml found in common locations"
    echo "Checking docker inspect for run command..."
    docker inspect "$OMADA_CONTAINER" --format '{{.Config.Env}}' 2>/dev/null
fi
echo ""

echo "=== VOLUME MOUNTS ==="
docker inspect "$OMADA_CONTAINER" --format '{{range .Mounts}}{{.Source}} -> {{.Destination}}{{"\n"}}{{end}}' 2>/dev/null
echo ""

echo "=== ALL RUNNING CONTAINERS ==="
docker ps --format "table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}"
echo ""

echo "============================================"
echo "DIAGNOSTICS COMPLETE"
echo "============================================"
