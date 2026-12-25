#!/bin/sh
# sound [on|off|load] : the speakers and the headphone socket. The sound processor's firmware is the maker's; it is read
# from this device's own l_agdsp_a, and only read. After rgslide-linux's rgslide-mainline-audio.
say() { echo "sound: $*"; }
M=/lib/modules/cube; B=/sys/devices/platform/audiocp_boot
load() { m=$1; shift; grep -q "^$(echo $m | tr - _) " /proc/modules || insmod $M/$m.ko "$@" 2>/dev/null; }
card() { grep -q sprdphone /proc/asound/cards 2>/dev/null; }
start() {
    card || {
        for m in unisoc-mailbox sprd-sipc-virt-bus sprd_power_manager sipc-core sprd-dma; do load $m; done
        for i in 1 2; do # what waits for another the first time finds it the second
            # the reserved memory of this device's tree, audio-mem and audiodsp-mem
            load audio_mem ddr32_base=0xaf700000 ddr32_size=0x300000 dspbin_base=0xafa00000 dspbin_size=0x600000
            for m in agdsp_access audio_sipc sprd_audcp_boot sprd_audcp_dvfs audio-dsp-dump audio-pipe sprd_apipe mcdt_hw_r2p0 \
                sprd-dmaengine-pcm sprd-platform-pcm-routing sprd-compr-2stage-dma snd-soc-sprd-vbc-v4 snd-soc-sprd-vbc-fe \
                snd-soc-sprd-codec-ump9620-power snd-soc-sprd-codec-ump9620-power-dev snd-soc-sprd-codec-ump9620 snd-soc-sprd-dummy-codec; do load $m; done
            load snd-soc-sprd-card dummy_on_defer=1
        done
        d=/sys/bus/platform/drivers/vbc-rxpx-codec-sc27xx
        card || { echo sound@0 > $d/unbind; sleep 1; echo sound@0 > $d/bind; sleep 2; } 2>/dev/null
    }
    card || { say "there is no sound card; dmesg may say why"; return 1; }
}
boot() { # the processor, from the beginning
    # Its block may only be touched while it is held awake (agdsp_access_en), or the whole device stops. What was held
    # before is not after this: let go of it, and route() takes it again.
    set_ agdsp_access_en 0
    p=; for d in /sys/class/block/sd*; do grep -qx PARTNAME=l_agdsp_a $d/uevent && p=/dev/${d##*/}; done
    [ -n "$p" ] && [ -w $B/start ] || { say "no firmware to start"; return 1; }
    echo 1 > $B/stop; dd if="$p" of=$B/agdsp bs=4096 count=1536 2>/dev/null && echo 1 > $B/start; sleep 1
}
plays() { head -c 38400 /dev/zero | timeout 5 aplay -q -D hw:0,1 -t raw -f S16_LE -r 48000 -c 2 --period-size=1024 --buffer-size=4096 2>>/run/sound.log; }
set_() { amixer -q -c 0 cset "name=$1" "$2" 2>/dev/null || say "no control \"$1\""; }
route() {
    while IFS='|' read -r n v; do set_ "$n" "$v"; done <<'I'
agdsp_access_en|1
S_NORMAL_AP01_P_CODEC SWITCH|1
ag_iis0_ext_sel_v2|aud_4ad_iis0_da0
VBC_IIS_MST_WIDTH_SET|WD_16BIT
VBC_IIS_TX0_WD_SEL|WD_16BIT
DSP VBC Profile Select|1078657024
VBC DAC0 AUD MDG Set|4096,4096
VBC DAC0 DG Set|30,30
VBC_MUX_AP01_DSP_PLY|AP01_TO_DSP_ENABLE
DAC LRCLK Select|invert
HPL Mixer DACLHPL Switch|1
HPR Mixer DACRHPR Switch|1
HPL EAR Sel|HPL
HPL Gain HPL Playback Volume|1
HPR Gain HPR Playback Volume|1
DA AOR Switch|1
AO Mixer AOL Switch|1
AO Mixer AOR Switch|1
HP Virt Switch|1
DAC Gain DAC Playback Volume|1,1
Inter PA Config|303
Speaker Function|1
Speaker1 Function|1
I
}
case ${1:-on} in
load) start;;
on)
    start || exit 1
    [ -e /run/sound ] || boot || exit 1
    for i in 1 2 3; do
        route; for j in 1 2 3; do plays && { touch /run/sound; say on; exit 0; }; done # the first after its start may stall
        rm -f /run/sound; boot || exit 1
    done
    say "nothing plays; dmesg may say why"; exit 1;;
off)
    for n in "Speaker1 Function" "Speaker Function" "HP Virt Switch" "HPL Mixer DACLHPL Switch" "HPR Mixer DACRHPR Switch" "S_NORMAL_AP01_P_CODEC SWITCH" agdsp_access_en; do set_ "$n" 0; done
    say off;;
esac
