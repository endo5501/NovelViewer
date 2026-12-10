# MP3 fixtures

Short MP3 files for the MP3 reference-voice decoding tests (`mp3-reference-decoding`).
Each audio file is a sine tone of about 3 seconds, except `short_vbr_24k.mp3` (0.3 seconds).

| File | What it checks |
|---|---|
| `mono_24k.mp3` | 24 kHz mono, CBR, no tags, no Xing header |
| `stereo_44k.mp3` | 44.1 kHz stereo (440 Hz left, 660 Hz right), CBR |
| `mono_24k_id3v2_cover.mp3` | `mono_24k.mp3` behind an ID3v2.3 tag holding a cover image |
| `mono_24k_id3v1.mp3` | `mono_24k.mp3` followed by a 128-byte ID3v1 tag |
| `vbr_24k.mp3` | 24 kHz mono, VBR with a Xing header |
| `short_vbr_24k.mp3` | as `vbr_24k.mp3`, short enough that the whole file is given to the decoder at once |
| `not_mp3.mp3` | text with an `.mp3` extension |
| `empty.mp3` | 0 bytes |

Recreate them from this folder with ffmpeg (built with libmp3lame) and python3:

```sh
ffmpeg -v error -y -f lavfi -i "sine=frequency=440:sample_rate=24000:duration=3" -ac 1 -c:a libmp3lame -b:a 48k -write_xing 0 -id3v2_version 0 mono_24k.mp3
ffmpeg -v error -y -f lavfi -i "sine=frequency=440:sample_rate=44100:duration=3" -f lavfi -i "sine=frequency=660:sample_rate=44100:duration=3" -filter_complex "[0][1]amerge=inputs=2" -ac 2 -c:a libmp3lame -b:a 96k -write_xing 0 -id3v2_version 0 stereo_44k.mp3
ffmpeg -v error -y -f lavfi -i "testsrc=size=64x64:duration=1" -frames:v 1 cover.png
ffmpeg -v error -y -i mono_24k.mp3 -i cover.png -map 0:a -map 1:v -c copy -id3v2_version 3 -metadata title="テスト" -metadata:s:v comment="Cover (front)" mono_24k_id3v2_cover.mp3
rm cover.png
cp mono_24k.mp3 mono_24k_id3v1.mp3
python3 -I -c "f=open('mono_24k_id3v1.mp3','ab');f.write(b'TAG'+b'title'.ljust(30,b'\0')+b'artist'.ljust(30,b'\0')+b'album'.ljust(30,b'\0')+b'2026'+b''.ljust(30,b'\0')+b'\xff')"
ffmpeg -v error -y -f lavfi -i "sine=frequency=440:sample_rate=24000:duration=3" -ac 1 -c:a libmp3lame -q:a 4 -id3v2_version 0 vbr_24k.mp3
ffmpeg -v error -y -f lavfi -i "sine=frequency=440:sample_rate=24000:duration=0.3" -ac 1 -c:a libmp3lame -q:a 4 -id3v2_version 0 short_vbr_24k.mp3
printf 'this is not an mp3 file\n' > not_mp3.mp3
: > empty.mp3
```

The encoder may differ slightly between ffmpeg versions, so the tests compare sample counts with a tolerance or against
`mono_24k.mp3`, never against exact byte content.
