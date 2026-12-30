# Meowdoku para KOReader 🐱

Un jueguito de lógica con gatitos para tu lector con [KOReader](https://koreader.rocks/):
coloca **un gatito en cada fila, cada columna y cada región de color**,
sin que dos gatitos se toquen, ni siquiera en diagonal.

![Tablero](previews/preview-board.png)

## Cómo se juega

- Toca una casilla para marcarla con **×**, otra vez para poner un **gatito**
  y otra para vaciarla.
- Si dos gatitos se molestan (misma fila, columna, región o se tocan),
  se marcan con un borde rojo.
- Todos los puzles tienen **una única solución**.

## Características

- **440 puzles**: Fácil 6×6, Normal 7×7, Difícil 8×8, Experto 9×9 y
  Maestro 10×10 (80 cada uno) y Leyenda 11×11 (40).
- Gatitos chibi con fondo transparente sobre regiones de colores pastel
  con patrones de líneas: se distinguen igual de bien en e-ink en
  blanco y negro que en pantallas a color (Kaleido).
- Temporizador por puzle, estadísticas con % completado y medallas.
- **Puzle del día** con racha de días seguidos.
- Selector de puzles por número (✓ = resuelto).
- × automáticas opcionales (las que pongas a mano nunca se borran solas).
- **Ver aciertos**: ✓ pequeño en la esquina de cada gato bien puesto.
- **¿Mal puesto?**: te señala un gatito equivocado con una × en su esquina,
  sin darte la solución.
- Pista, reiniciar, puzle nuevo y guardado automático de tu partida.
- Sin animaciones, pensado para e-ink.

![Estadísticas](previews/preview-stats.png)
![Victoria](previews/preview-victory.png)

## Instalación

### Con la AppStore de KOReader (recomendado)

Si tienes instalado el plugin
[AppStore](https://github.com/omer-faruq/appstore.koplugin), busca
**Meowdoku** en la tienda y pulsa instalar. Las actualizaciones te
llegarán por el mismo sitio.

### Manual

1. Descarga `meowdoku.koplugin.zip` de la última
   [release](../../releases) y descomprímelo.
2. Copia la carpeta `meowdoku.koplugin` dentro de la carpeta
   `koreader/plugins/` de tu lector.
3. Reinicia KOReader y abre **Meowdoku** desde el menú de herramientas.

Tu partida y tus estadísticas se guardan en
`koreader/settings/meowdoku.lua`, así que actualizar el plugin no las borra.

## Donaciones ☕

Meowdoku es gratis y de código abierto. Si te gusta y quieres invitarme
a un café, puedes hacerlo en Ko-fi:

**[ko-fi.com/KO-FI-LINK](https://ko-fi.com/KO-FI-LINK)** <!-- TODO: enlace real -->

## Licencia

[AGPL-3.0](LICENSE), la misma que KOReader.

---

# Meowdoku for KOReader 🐱 (English)

A cute logic puzzle for your e-reader running [KOReader](https://koreader.rocks/):
place **one cat in every row, column and coloured region**, with no two
cats touching, not even diagonally. Tap a cell to cycle empty → × → cat.
Every puzzle has a **unique solution**.

- **440 puzzles**: 6×6 to 10×10 (80 each) and 11×11 (40).
- Transparent chibi cat sprites over pastel regions with line patterns,
  readable on both black & white and Kaleido colour e-ink.
- Per-puzzle timer, statistics with completion % and medals, daily
  puzzle with streak, puzzle picker, optional automatic × marks,
  correct-cat corner ✓, a "wrong cat?" hint that flags a misplaced cat
  with a corner ×, and automatic saving. No animations.

**Install:** search for **Meowdoku** in the KOReader
[AppStore plugin](https://github.com/omer-faruq/appstore.koplugin), or
download `meowdoku.koplugin.zip` from [Releases](../../releases), unzip it
and copy `meowdoku.koplugin` into `koreader/plugins/`, then restart KOReader.

**Donations:** Meowdoku is free and open source. If you enjoy it, you can
buy me a coffee on Ko-fi: **[ko-fi.com/KO-FI-LINK](https://ko-fi.com/KO-FI-LINK)**

**License:** [AGPL-3.0](LICENSE), same as KOReader.
