#!/usr/bin/env bash
# shellcheck disable=SC2034
# ==============================================================================
# Hiveton H5000M + MT5700M-CN (China Mainland 5G SA) cake-autorate Configuration
# ==============================================================================
# IMPORTANT:
# 1. Verify your ingress IFB interface name after enabling CAKE on eth2:
#       tc qdisc show | grep cake
#    QoSmate uses `ifb-eth2`; sqm-scripts uses `ifb4eth2`. Adjust `dl_if` if needed.
# 2. Do NOT run both `qosmate-autorate` and `cake-autorate` simultaneously.
# 3. All reflectors strictly use China Mainland low-latency DNS nodes (NO overseas IPs).

dl_if=ifb-eth2
ul_if=eth2

adjust_dl_shaper_rate=1
adjust_ul_shaper_rate=1

# Calibrated for 1000/300 Mbps China 5G SA cellular link (Kbit/s)
min_dl_shaper_rate_kbps=50000
base_dl_shaper_rate_kbps=250000
max_dl_shaper_rate_kbps=800000

min_ul_shaper_rate_kbps=25000
base_ul_shaper_rate_kbps=95000
max_ul_shaper_rate_kbps=260000

connection_active_thr_kbps=2000

# Keep logs off by default to preserve RAM and avoid /tmp churn during 7x24 operation
output_processing_stats=0
output_load_stats=0
output_reflector_stats=0
output_summary_stats=0
output_cpu_stats=0
output_cpu_raw_stats=0
log_to_file=0
debug=0

# *** OVERRIDES (China Mainland Reflectors ONLY) ***
pinger_binary=fping
reflector_type=icmp
reflectors=(
	"223.5.5.5"       # AliDNS Primary
	"223.6.6.6"       # AliDNS Secondary
	"119.29.29.29"    # Tencent DNSPod
	"180.76.76.76"    # Baidu DNS
	"114.114.114.114" # 114DNS
	"202.96.128.86"   # Guangdong Telecom DNS
)
no_pingers=4
reflector_ping_interval_s=0.25

# Slightly relaxed cellular OWD delta thresholds suited for 5G SA (~25-35ms baseline)
dl_owd_delta_thr_ms=25.0
ul_owd_delta_thr_ms=25.0
dl_avg_owd_delta_max_adjust_up_thr_ms=10.0
ul_avg_owd_delta_max_adjust_up_thr_ms=10.0
