"""Patch Claude Code's native stream handler and transcript view, without a plugin."""
import re
import struct
import sys
from pathlib import Path

def replace(source, pattern, edit):
    match, = re.finditer(pattern, source)
    return source[:match.start()] + edit(match) + source[match.end():]

def stream(source):
    # Shorten repeated event accesses to keep the module within its original slot.
    def edit(m):
        event, options, delta, count = m.groups()
        body = re.sub(rf'\b{event}\.event\b', "$ev", m[0])
        start = body.index("{") + 1
        body = body[:start] + f"let $ev={event}.event,$set={options}.onStreamingThinking;" + body[start:]
        start = body.index('case"thinking_delta":')
        end = body.index('case"signature_delta":', start)
        body = body[:start] + (
            'case"thinking_delta":{let{thinking:t,estimated_tokens:k}=$ev.delta;'
            'if(t)$set?.(p=>({thinking:(p?.isStreaming?p.thinking:"")+t,isStreaming:!0}));'
            f'if(typeof k==="number"||t){delta}?.({{type:"thinking_progress",estimatedTokensDelta:typeof k==="number"?k:{count}(t)}});return}}'
        ) + body[end:]
        if body.count('case"content_block_stop":return;') != 1:
            raise ValueError("unknown block lifecycle")
        return body.replace('case"content_block_stop":return;', 'case"content_block_stop":$set?.(p=>p?.isStreaming?null:p);return;').replace('case"content_block_start":switch', 'case"content_block_start":$set?.(()=>null);switch')
    return replace(source, r'function \w+\((\w+),(\w+),\w+\)\{let\{onSetStreamMode:\w+,onApiMetrics:(\w+),[^}]+\}=[^;]+;.{0,2400}?case"thinking_delta":.{0,380}?estimatedTokensDelta:(\w+)\(\w+\.thinking\).{0,650}?default:\w+\?\.\("responding"\);return\}\}', edit)

def view(source):
    def edit_args(main, props, loading, hook, turn, render, provider, value, children):
        return (f'let $l={hook}({loading}&&{main}&&{props}.screen==="transcript"?{turn}?.stream:null,p=>p.streamingThinking);'
                f'return {render}({provider},{{value:{value},children:[{children},'
                r'$l?.isStreaming&&e(n,{dimColor:!0,children:"\u2234 "+$l.thinking})]})}')
    # The last memoized row list needs to update with each new chunk.
    if "e(n,{dimColor:!0,children:" not in source:
        raise ValueError("unknown text renderer")
    marker, = re.finditer(r'(\w+)=\w+\.kind==="live"&&\w+\.focused\.isMain,\w+=\1&&(\w+)\.screen==="prompt".{0,180}?,(\w+)=(\w+)\((\w+),\w+\)\?\?!1,\w+=\4\(\(\1\?\5:null\)\?\.stream,', source)
    tail, = re.finditer(r'let \w+;if\([^;]{10,180}\)\w+=(\w+)\((\w+\.Provider),\{value:([\w$]+),children:\[([\w,$]+)\]\}\),[^;]+;else \w+=\w+\[\d+\];return \w+\}', source[marker.end():marker.end()+6000])
    return source[:marker.end()+tail.start()] + edit_args(*marker.groups(), *tail.groups()) + source[marker.end()+tail.end():]

data = bytearray(Path(sys.argv[1]).read_bytes())
# Bun's pre-AOT trailer holds the payload size and a table of 52-byte module records.
end, = [m.start() for m in re.finditer(b'\n---- Bun! ----\n', data) if m.start() > len(data)//2]
size, table, length = struct.unpack_from("<QII", data, end-32)
base = end-32-size
if base < 8 or table+length > size or length%52 or data[base+0x3ff8:base+0x4000]==b'BUNAOT01' or struct.unpack_from("<Q",data,base-8)[0]!=size+48:
    raise ValueError("unsupported Bun layout")
for key, transform in [(b'let{onSetStreamMode:',stream),(b'.focused.isMain,',view)]:
    records = range(base+table,base+table+length,52)
    slots = []
    for record in records:
        offset, length_js = struct.unpack_from("<II",data,record+8)
        if offset+length_js <= table and data.find(key,base+offset,base+offset+length_js)>=0:
            slots.append((record,base+offset,length_js))
    (record, start, n), = slots
    source = data[start:start+n].decode()
    changed = transform(source).encode()
    if len(changed)>n:
        raise ValueError("not enough space")
    data[start:start+n] = changed.ljust(n)
    # Clear just this module's bytecode pointer so Bun uses the patched JS.
    struct.pack_into("<II",data,record+24,0,0)
Path(sys.argv[2]).write_bytes(data)
Path(sys.argv[2]).chmod(0o755)
