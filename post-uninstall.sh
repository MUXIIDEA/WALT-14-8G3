#!/system/bin/sh
CONF_DIR="/data/adb/walt_config"
LOG_FILE="/data/adb/walt_log.txt"

# 终止后台进程
pkill -f "walt_config" 2>/dev/null
pkill -f "sleep 120" 2>/dev/null

# 删除外置配置和日志
rm -rf "${CONF_DIR}" 2>/dev/null
rm -f "${LOG_FILE}" 2>/dev/null
