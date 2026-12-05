"""Keep only the libVLC plugins the game needs for video cutscenes (mp4/webm/mkv/ogg + sound).
Usage: python prune_vlc.py <hxCodec>/project/vlc/dll/Windows   (used by the Windows build)"""
import glob, os, sys

KEEP = """
access/libfilesystem_plugin.dll
access/libimem_plugin.dll
audio_filter/*
audio_mixer/*
audio_output/*
codec/libavcodec_plugin.dll
codec/libfaad_plugin.dll
codec/libvorbis_plugin.dll
codec/libopus_plugin.dll
codec/libtheora_plugin.dll
codec/libmpg123_plugin.dll
codec/libaraw_plugin.dll
codec/liblpcm_plugin.dll
codec/libflac_plugin.dll
codec/libd3d11va_plugin.dll
codec/libdxva2_plugin.dll
codec/libddummy_plugin.dll
codec/libedummy_plugin.dll
codec/libdav1d_plugin.dll
codec/libvpx_plugin.dll
codec/libadpcm_plugin.dll
codec/libg711_plugin.dll
demux/libmp4_plugin.dll
demux/libmkv_plugin.dll
demux/libogg_plugin.dll
demux/libavi_plugin.dll
demux/libes_plugin.dll
demux/libh26x_plugin.dll
demux/libwav_plugin.dll
demux/libmpgv_plugin.dll
demux/libps_plugin.dll
demux/libts_plugin.dll
demux/libasf_plugin.dll
demux/librawvid_plugin.dll
packetizer/*
video_chroma/*
video_output/*
stream_filter/*
misc/*
d3d11/*
d3d9/*
""".split()

root = os.path.join(sys.argv[1], "plugins")
keep = set()
for pattern in KEEP:
    keep |= {os.path.normpath(p) for p in glob.glob(os.path.join(root, pattern))}
removed = 0
for dirpath, dirs, files in os.walk(root, topdown=False):
    for f in files:
        p = os.path.normpath(os.path.join(dirpath, f))
        if p not in keep:
            os.remove(p)
            removed += 1
    if not os.listdir(dirpath):
        os.rmdir(dirpath)
print("libVLC plugins kept:", len(keep), "removed:", removed)
