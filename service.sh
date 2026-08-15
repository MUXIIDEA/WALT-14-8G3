#!/system/bin/sh
MODDIR=${0%/*}
# 持久配置目录（升级模块不覆盖）
CONF_DIR="/data/adb/walt_config"
# 模块内置模板目录
TEMPLATE_DIR="${MODDIR}/conf"
LOG_FILE="/data/adb/walt_log.txt"

# 创建配置目录
mkdir -p ${CONF_DIR}

# 首次启动复制模板，已有文件不覆盖
[ ! -f ${CONF_DIR}/whitelist.txt ] && cp ${TEMPLATE_DIR}/whitelist.txt ${CONF_DIR}/
[ ! -f ${CONF_DIR}/media_list.txt ] && cp ${TEMPLATE_DIR}/media_list.txt ${CONF_DIR}/
[ ! -f ${CONF_DIR}/bg_list.txt ] && cp ${TEMPLATE_DIR}/bg_list.txt ${CONF_DIR}/

# 日志打印函数，自动限制500行
log_print() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> ${LOG_FILE}
    linecount=$(wc -l ${LOG_FILE} | awk '{print $1}')
    [ "$linecount" -gt 500 ] && tail -n 300 ${LOG_FILE} > ${LOG_FILE}.tmp && mv ${LOG_FILE}.tmp ${LOG_FILE}
}

# ===================== 延迟启动，避开小米perf服务抢占 =====================
sleep 70
log_print "===== WALT调度模块启动完成 ====="

# ===================== 清理第三方调度冲突 =====================
# 禁用其他模块调度脚本
chmod 644 /data/adb/modules/*/service.sh 2>/dev/null
chmod 644 /data/adb/modules/*/post-fs-data.sh 2>/dev/null
chmod 755 "$MODDIR/service.sh" 2>/dev/null

# 查杀第三方调度进程
killall -q uperf uperfd 2>/dev/null
killall -q yakt yakt_daemon 2>/dev/null
killall -q scene scene_daemon lp_daemon 2>/dev/null
killall -q game_turbo_daemon 2>/dev/null
killall -q perf2 miperf2 2>/dev/null
log_print "已清理第三方调度守护进程"

# ===================== CPU频率节点权限 =====================
for cpu in 0 1 2 3 4 5 6 7; do
    chmod 644 /sys/devices/system/cpu/cpu${cpu}/cpufreq/scaling_min_freq
    chmod 644 /sys/devices/system/cpu/cpu${cpu}/cpufreq/scaling_max_freq
done

# ===================== CPU频率区间（亮屏默认 · 控温优化） =====================
# 小核 cpu0 cpu1
echo 364800 > /sys/devices/system/cpu/cpu0/cpufreq/scaling_min_freq
echo 2150400 > /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq
echo 364800 > /sys/devices/system/cpu/cpu1/cpufreq/scaling_min_freq
echo 2150400 > /sys/devices/system/cpu/cpu1/cpufreq/scaling_max_freq

# 中核 cpu2 cpu3 cpu4
echo 499200 > /sys/devices/system/cpu/cpu2/cpufreq/scaling_min_freq
echo 2515200 > /sys/devices/system/cpu/cpu2/cpufreq/scaling_max_freq
echo 499200 > /sys/devices/system/cpu/cpu3/cpufreq/scaling_min_freq
echo 2515200 > /sys/devices/system/cpu/cpu3/cpufreq/scaling_max_freq
echo 499200 > /sys/devices/system/cpu/cpu4/cpufreq/scaling_min_freq
echo 2515200 > /sys/devices/system/cpu/cpu4/cpufreq/scaling_max_freq

# 大核 cpu5 cpu6（下调峰值，压制瞬时发热）
echo 499200 > /sys/devices/system/cpu/cpu5/cpufreq/scaling_min_freq
echo 2841600 > /sys/devices/system/cpu/cpu5/cpufreq/scaling_max_freq
echo 499200 > /sys/devices/system/cpu/cpu6/cpufreq/scaling_min_freq
echo 2841600 > /sys/devices/system/cpu/cpu6/cpufreq/scaling_max_freq

# 超大核 cpu7（核心控温，大幅压低峰值）
echo 364800 > /sys/devices/system/cpu/cpu7/cpufreq/scaling_min_freq
echo 2745600 > /sys/devices/system/cpu/cpu7/cpufreq/scaling_max_freq

# ===================== 全局切换为WALT调频器 =====================
for cpu in 0 1 2 3 4 5 6 7; do
    echo "walt" > /sys/devices/system/cpu/cpu${cpu}/cpufreq/scaling_governor
done
log_print "已切换所有核心为WALT调频器"

# ===================== WALT核心参数（亮屏 · 均衡温控） =====================
# up_load：超过该负载升频（数值越大越省电/升温越慢）
# down_load：低于该负载降频
for cpu in 0 1 2 3 4 5 6 7; do
    echo 80 > /sys/devices/system/cpu/cpu${cpu}/cpufreq/walt/up_load
    echo 40 > /sys/devices/system/cpu/cpu${cpu}/cpufreq/walt/down_load
    echo 50000 > /sys/devices/system/cpu/cpu${cpu}/cpufreq/walt/sampling_rate
done
log_print "WALT亮屏均衡参数已写入"

# ===================== GPU温控限制 =====================
chmod 644 /sys/class/kgsl/kgsl-3d0/max_pwrlevel
chmod 644 /sys/class/kgsl/kgsl-3d0/min_pwrlevel
echo 7 > /sys/class/kgsl/kgsl-3d0/max_pwrlevel
echo 0 > /sys/class/kgsl/kgsl-3d0/min_pwrlevel
log_print "GPU功耗限制已写入"

# ===================== 应用功耗限制函数 =====================
# 温和限制（小说/短视频前台）
limit_media_app() {
    pidlist=$(pidof $1)
    [ -n "$pidlist" ] && for pid in $pidlist; do
        renice 5 -p $pid 2>/dev/null
    done
}

# 严格后台限制（仅小核中核，高nice）
limit_bg_app() {
    pidlist=$(pidof $1)
    [ -n "$pidlist" ] && for pid in $pidlist; do
        renice 10 -p $pid 2>/dev/null
        echo $pid > /dev/cpuset/background/tasks 2>/dev/null
        echo $pid > /dev/cpuset/cpu_little/tasks 2>/dev/null
    done
}

# ===================== 模式切换函数 =====================
# 亮屏正常模式
set_mode_normal() {
    # 恢复大核频率
    echo 2841600 > /sys/devices/system/cpu/cpu5/cpufreq/scaling_max_freq
    echo 2841600 > /sys/devices/system/cpu/cpu6/cpufreq/scaling_max_freq
    # 恢复超大核频率
    echo 2745600 > /sys/devices/system/cpu/cpu7/cpufreq/scaling_max_freq
    # 恢复WALT均衡参数
    for cpu in 0 1 2 3 4 5 6 7; do
        echo 80 > /sys/devices/system/cpu/cpu${cpu}/cpufreq/walt/up_load
        echo 40 > /sys/devices/system/cpu/cpu${cpu}/cpufreq/walt/down_load
        echo 50000 > /sys/devices/system/cpu/cpu${cpu}/cpufreq/walt/sampling_rate
    done
    log_print "[模式切换] 已切换为亮屏正常模式"
}

# 息屏深度省电模式
set_mode_idle() {
    # 压低大核频率
    echo 2400000 > /sys/devices/system/cpu/cpu5/cpufreq/scaling_max_freq
    echo 2400000 > /sys/devices/system/cpu/cpu6/cpufreq/scaling_max_freq
 