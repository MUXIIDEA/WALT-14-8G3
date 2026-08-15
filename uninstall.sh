#!/system/bin/sh
CONF_DIR="/data/adb/walt_config"
LOG_FILE="/data/adb/walt_log.txt"

echo "开始清理WALT调度模块残留..."
# 终止后台进程
pkill -f "walt_config" 2>/dev/null
pkill -f "sleep 120" 2>/dev/null

# 删除配置和日志
rm -rf "${CONF_DIR}" 2>/dev/null
rm -f "${LOG_FILE}" 2>/dev/null
echo "清理完成！请在面具内卸载模块后重启手机"
