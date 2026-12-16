# Assetto Treno · What’s Missing?

[Watch the 80-second trailer](Assetto-Treno.mp4) · 1080p · 30 fps · stereo

All driving footage was captured in Assetto Corsa at Monza with Assetto Treno v0.3.0. The race uses Mazda 787Bs. After the start, a temporary filming script placed and paced the cars in staggered formation, moved the train’s rolling start earlier on the straight and controlled the cameras. The script released each car from formation before the train reached it. The mod’s one-way collision code handled the impacts.

The crash at 00:18 runs at 1.25× speed. [The contact log](contacts.csv) records all 26 car IDs from the front carriage’s CSP collision callback in that take. Times are seconds on the filming clock. Speeds are readings at callback time and may already reflect an impact. The slow-motion shots at 01:06 come from a separate take. Normal race starts produce different results.

The cab speed and handle graphics use readings from the filmed run. [Titles](titles.ass) contains the timed graphics for the edit. [Audio](audio.py) generates the original music, horn, engines and effects for the trailer. The mod itself has no custom train audio. To render the soundtrack with NumPy installed, run `python3 trailer/audio.py /tmp/score.wav` from the project root.
