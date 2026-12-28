# Prompts Google Flow & Lyria · Inglés (`eng-u3`)

Tema: **How does technology help us?** (Unit 3 · How does technology help us?)

## 1. Referências de personagem (anexar no Google Flow)

- `godot-app/assets/mia/mia.webp` → `@Mia`
- `godot-app/assets/cat/gatuno.png` → `@Gatuno`

## 2. Clipes Veo 3.1 Lite / Fast (`16:9`, `720p`)

Salve cada clipe gerado em `tools/video-packs/eng-u3/clips/`:

1. **`clips/cena1.mp4`** — *Tecnología que ya conoces*
   > `16:9 720p, 3D Pixar animated style, cheerful modern kids study desk with a friendly glowing tablet, colorful headphones and green/red glowing stars, @Mia waves cheerfully and introduces the topic with playful sparkles of curiosity while @Gatuno sits beside her tilting his head, vibrant child-friendly colors, soft warm lighting, gentle camera push-in, no text, no letters, no numbers, no speech, soft ambient sound only`

2. **`clips/cena2.mp4`** — *Los amigos de la pantalla*
   > `16:9 720p, 3D Pixar animated style, cheerful modern kids study desk with a friendly glowing tablet, colorful headphones and green/red glowing stars, @Mia explores 'Los amigos de la pantalla' (tablet, screen, mouse) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

3. **`clips/cena3.mp4`** — *La palabra con superpoder «can»*
   > `16:9 720p, 3D Pixar animated style, cheerful modern kids study desk with a friendly glowing tablet, colorful headphones and green/red glowing stars, @Mia explores 'La palabra con superpoder «can»' (can = puede hacerlo) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

4. **`clips/cena4.mp4`** — *Luz verde y luz roja*
   > `16:9 720p, 3D Pixar animated style, cheerful modern kids study desk with a friendly glowing tablet, colorful headphones and green/red glowing stars, @Mia explores 'Luz verde y luz roja' (can (sí) · can't (no)) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

5. **`clips/cena5.mp4`** — *Sin memorizar hoy*
   > `16:9 720p, 3D Pixar animated style, cheerful modern kids study desk with a friendly glowing tablet, colorful headphones and green/red glowing stars, @Mia gives an encouraging smile and high-fives @Gatuno happily in a warm celebratory mood, vibrant child-friendly colors, soft warm lighting, smooth slow zoom out, no text, no letters, no numbers, no speech, soft ambient sound only`

## 3. Música de fundo (Google Music / Lyria)

Opcionalmente salve em `tools/video-packs/eng-u3/musica/trilha_usuario.mp3` (ou `.wav`):

> `Upbeat, friendly children's educational background music, warm synth bells, soft acoustic guitar, light cheerful beat around 108 BPM, pure instrumental, no vocals, loop-friendly, 90 seconds`

## 4. Gerar e publicar no perfil mobile

```powershell
python tools/produce_explore_video.py --build eng-u3
python tools/produce_explore_video.py --publish eng-u3 --out-dir tools/video-packs/eng-u3/out
```
