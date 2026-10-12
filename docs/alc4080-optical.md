# ALC4080 optical output

Asura’s rear audio is the Realtek ALC4080 on the ROG STRIX Z790-I GAMING
WIFI. It is a USB Audio device (`0b05:1a7a`), not the Intel HDA controller
at `00:1f.3`. That controller has no codec. ALSA calls the USB card
`Audio` / `USB Audio`.

The chip has two playback endpoints. They can be open at the same time.

| ALSA device | USB interface | Jack | Mixer mute |
|---|---|---|---|
| `hw:Audio,0` | 3 | Headphone | `PCM` index 0 |
| `hw:Audio,1` | 4 | Optical S/PDIF | `PCM` index 1 |

PipeWire’s sink is named **USB Audio Digital Stereo (IEC958)** and opens
`iec958:<card>`. The generic USB profile treats IEC958 as device 0, so that
sink was the empty headphone jack. Spotify and other apps followed it and
produced silence. A tone sent straight to `hw:Audio,1` came out of the
optical port.

The ALC4080 UCM profile (`/usr/share/alsa/ucm2/USB-Audio/Realtek/ALC4080-HiFi.conf`)
expects S/PDIF on PCM device 3. This card has no `Audio #3` device, so UCM
drops S/PDIF, and PipeWire logs `No UCM verb is valid` and keeps the generic
IEC958 profile. Do not try to fix this by selecting the **Pro Audio** card
profile as the normal setup. The last time that profile was selected,
WirePlumber failed to open every endpoint and left the card on **Off**,
which removes the USB sink. Zen then fell through to the GPU HDMI output.

## Fix

`~/.asoundrc` is not in this repo. It does two things: it makes this card’s
IEC958 device open PCM 1, and it turns the optical mute on when that device
opens. The feature unit enumerates muted, and opening the PCM sets the mute
again. PipeWire’s IEC958 route has no hardware mute, so it never clears the
switch. `alsa-restore.service` only writes back whatever was stored; it does
not stop the chip from muting on the next open.

```
# ROG STRIX Z790-I ALC4080: optical S/PDIF is PCM device 1, not device 0.
# PipeWire's "Digital Stereo (IEC958)" sink opens iec958:<card>.
cards.USB-Audio.pcm.iec958_device."USB Audio" 1

cards.USB-Audio."USB Audio".pcm.iec958 {
	@args [ CARD AES0 AES1 AES2 AES3 ]
	@args.CARD { type string }
	@args.AES0 { type integer }
	@args.AES1 { type integer }
	@args.AES2 { type integer }
	@args.AES3 { type integer }
	type hooks
	slave.pcm {
		type hw
		card $CARD
		device 1
	}
	hooks.0 {
		type ctl_elems
		hook_args [
			{
				interface MIXER
				name "PCM Playback Switch"
				index 1
				lock false
				preserve false
				optional false
				value on
			}
		]
	}
}
```

PipeWire reads ALSA config when it opens the PCM. After editing
`~/.asoundrc`:

```sh
systemctl --user restart pipewire wireplumber pipewire-pulse
```

The card profile stays `output:iec958-stereo+input:analog-stereo`. The saved
default sink stays `alsa_output.usb-Generic_USB_Audio-00.iec958-stereo`.

## Check

While something is playing:

```sh
fuser -v /dev/snd/pcmC2D1p
amixer -c Audio sget 'PCM',1
wpctl status
```

`pipewire` should be the only holder of `pcmC2D1p` (the `C2` index follows
the card number and can change). `PCM`,1 should be `[on]`. The stream should
read `USB Audio #1`, not `USB Audio`. `pcmC2D0p` should be idle.

A direct check that does not go through PipeWire:

```sh
amixer -c Audio sset 'PCM',1 unmute
speaker-test -D plughw:Audio,1 -c 2 -t wav -l 1
```

A working optical port shows a red light in the bare TOSLINK plug during
that tone.

## Both jacks

There is still only one USB sink, and `~/.asoundrc` aims it at optical.
Nothing in the volume menu moves that sink to the headphone jack.

**Pro Audio** is the profile that creates one sink per playback device
(headphones first, optical second). `wpctl set-default <id>` then chooses
which one new apps follow. Treat that as a trial: if the USB sink
disappears, the card profile is **Off**. Put the working profile back:

```sh
pactl set-card-profile alsa_card.usb-Generic_USB_Audio-00 output:iec958-stereo+input:analog-stereo
```

The two mutes are independent. Headphones are `PCM`,0. Optical is `PCM`,1.
Unmuting one does not route audio to the other jack.

## Do not

- Select **Pro Audio** and walk away. A failed open leaves the card on
  **Off**.
- Assume a silent IEC958 sink means a bad TOSLINK cable. Confirm `fuser` is
  on `pcmC*D1p` and that `PCM`,1 is `[on]` first.
- Edit `/usr/share/alsa/cards/USB-Audio.conf`. The card file loads after
  `~/.asoundrc` and will replace a `USB-Audio.pcm.iec958` override. The
  `cards.USB-Audio."USB Audio".pcm.iec958` key above is the one ALSA looks
  up.
