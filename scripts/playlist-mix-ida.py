# IDA Python: find code references to playlist-mixing UI/state names in the loaded Spotify binary.
# Run from IDA's Python console or File > Script file. Output goes to Output window.
import ida_bytes
import ida_funcs
import ida_name
import idaapi
import idautils
import idc

NEEDLES = (
    "MixingTransitionView",
    "MixingTransitionElementUI.TransitionView",
    "TrackRowElement.FooterWrapper",
    "MixingEditPageRoute",
    "notBeatMatchedTracksInfo",
    "backendAutoTransitionEnabled",
    "transitionCurationEnabled",
    "playlistReorderingForMixEntrypointEnabled",
    "playlist-mixing",
    "Edit transition",
)

def containing_function(ea):
    fn = ida_funcs.get_func(ea)
    return fn.start_ea if fn else idaapi.BADADDR

def run():
    strings = idautils.Strings()
    found = 0
    for item in strings:
        value = str(item)
        if not any(n.lower() in value.lower() for n in NEEDLES):
            continue
        found += 1
        print("\n[playlist-mix] string %s @ %s: %r" % (item.ea, hex(item.ea), value))
        seen = set()
        for xr in idautils.XrefsTo(item.ea, 0):
            fn = containing_function(xr.frm)
            key = fn if fn != idaapi.BADADDR else xr.frm
            if key in seen:
                continue
            seen.add(key)
            label = ida_name.get_name(key) or "sub_%X" % key
            print("  xref %s -> %s (%s)" % (hex(xr.frm), hex(key), label))
            # Show the local reference context, useful when the string is loaded indirectly.
            start = max(xr.frm - 0x10, fn if fn != idaapi.BADADDR else xr.frm - 0x10)
            end = min(xr.frm + 0x18, idaapi.get_func_attr(fn, idaapi.FUNCATTR_END) if fn != idaapi.BADADDR else xr.frm + 0x18)
            ea = start
            while ea != idaapi.BADADDR and ea < end:
                print("    %s" % idc.generate_disasm_line(ea, 0))
                ea = idc.next_head(ea, end)
    print("\n[playlist-mix] matched %d strings" % found)

run()
