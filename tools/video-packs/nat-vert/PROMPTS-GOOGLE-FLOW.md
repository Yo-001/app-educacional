# Prompts Google Flow & Lyria · Ciencias da Natureza (`nat-vert`)

Tema: **Animais vertebrados** (Próximo paso · Animais vertebrados)

## 1. Referências de personagem (anexar no Google Flow)

- `godot-app/assets/mia/mia.webp` → `@Mia`
- `godot-app/assets/cat/gatuno.png` → `@Gatuno`

## 2. Clipes Veo 3.1 Lite / Fast (`16:9`, `720p`)

Salve cada clipe gerado em `tools/video-packs/nat-vert/clips/`:

1. **`clips/cena1.mp4`** — *Os curmáns dos invertebrados*
   > `16:9 720p, 3D Pixar animated style, sunny green nature park with clear pond, soft grass, friendly forest animals and gentle sunlight, @Mia waves cheerfully and introduces the topic with playful sparkles of curiosity while @Gatuno sits beside her tilting his head, vibrant child-friendly colors, soft warm lighting, gentle camera push-in, no text, no letters, no numbers, no speech, soft ambient sound only`

2. **`clips/cena2.mp4`** — *Toca as túas costas*
   > `16:9 720p, 3D Pixar animated style, sunny green nature park with clear pond, soft grass, friendly forest animals and gentle sunlight, @Mia explores 'Toca as túas costas' (Fila de ósos: columna vertebral) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

3. **`clips/cena3.mp4`** — *Os 5 equipos do parque*
   > `16:9 720p, 3D Pixar animated style, sunny green nature park with clear pond, soft grass, friendly forest animals and gentle sunlight, @Mia explores 'Os 5 equipos do parque' (5 equipos de animais) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

4. **`clips/cena4.mp4`** — *O traxe de cada equipo*
   > `16:9 720p, 3D Pixar animated style, sunny green nature park with clear pond, soft grass, friendly forest animals and gentle sunlight, @Mia explores 'O traxe de cada equipo' (Pelo, plumas, escamas, pel) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

5. **`clips/cena5.mp4`** — *Os 5 equipos presentados*
   > `16:9 720p, 3D Pixar animated style, sunny green nature park with clear pond, soft grass, friendly forest animals and gentle sunlight, @Mia gives an encouraging smile and high-fives @Gatuno happily in a warm celebratory mood, vibrant child-friendly colors, soft warm lighting, smooth slow zoom out, no text, no letters, no numbers, no speech, soft ambient sound only`

## 3. Música de fundo (Google Music / Lyria)

Opcionalmente salve em `tools/video-packs/nat-vert/musica/trilha_usuario.mp3` (ou `.wav`):

> `Warm, soothing children's nature background music, acoustic guitar, soft flute, gentle marimba and light percussion, peaceful curious tempo around 100 BPM, pure instrumental, no vocals, loop-friendly, 90 seconds`

## 4. Gerar e publicar no perfil mobile

```powershell
python tools/produce_explore_video.py --build nat-vert
python tools/produce_explore_video.py --publish nat-vert --out-dir tools/video-packs/nat-vert/out
```
