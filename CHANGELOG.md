# Changelog

## v1.1.0-alpha — 2027-01-01

Primera versión **alpha** pública, para que otras personas la prueben
en sus lectores. Probada en un PocketBook Verse Pro Color (Kaleido):
se juega sin parpadeos al tocar, a color y en blanco y negro.

- Correcciones tras la primera prueba en un lector real: carga del
  plugin, cronómetro sin refrescar toda la pantalla, detección de
  pantalla a color, tablero que cabe en pantalla, toque exacto en
  la casilla, gatitos con transparencia, botones que responden,
  cuadrícula a color en modo Color, gatitos en gris sin halo en
  modo blanco y negro, y Medallas/Datos como ventana flotante.
- Nota: si la pantalla muestra residuos, alternar una vez entre
  Blanco y negro y Color la refresca limpiamente.

## v1.1.0 — 2026-12-31

- Arte nuevo: 9 gatitos, 25 medallas e
  ilustración de victoria (gatito sobre un libro), fondo transparente.
- Sistema de 25 logros en 5 categorías (Progreso, Precisión,
  Velocidad, Constancia, Especiales) con página de medallas propia:
  las bloqueadas son secretas (medalla gris pixelada con "?", sin
  nombre ni descripción); al tocar una ganada se explica por qué.
- Estadísticas con ilustración, barras de progreso por nivel, racha
  y contador de medallas; victoria con ilustración y medallas nuevas.
- El puzzle al azar (Nuevo y cambio de nivel) ya no repite puzzles
  completados. Botón "Puzles" renombrado a "Puzzles".
- Las medallas del sistema anterior se migran al nuevo.

## v1.0.0 — 2026-12-30

Primera versión para KOReader. El juego se llama **MiauDoku**
(antes Meowdoku); la partida guardada se migra automáticamente.

- 440 puzles con solución única: Fácil 6×6, Normal 7×7, Difícil 8×8,
  Experto 9×9, Maestro 10×10 (80 cada uno) y Leyenda 11×11 (40).
- Gatitos chibi con fondo transparente (alfa verificado) sobre regiones
  pastel con patrones de líneas, legibles en e-ink B/N y Kaleido.
- Temporizador, estadísticas con % y medallas, puzle del día con racha.
- Selector de puzles con ✓, × automáticas opcionales, ver aciertos con
  ✓ en la esquina, ¿Mal puesto? con × en la esquina del gato equivocado.
- Guardado automático de partida, estadísticas y opciones.
- Botones redondeados estilo píldora kawaii
  (niveles, Pista/Reiniciar/Nuevo, Del día/Puzles/Datos/¿Mal puesto?
  y los interruptores Ver aciertos / × automáticas); el nivel activo
  y los interruptores encendidos se rellenan de rosa, legible también
  en e-ink blanco y negro.
- Adaptación automática a lectores sin color: detecta la pantalla con
  Device:hasColorScreen() (y Screen:isColorEnabled()) y usa un modo
  blanco y negro dedicado — cada región con un tono de gris bien
  separado más su patrón de líneas, gatos con halo blanco, botones
  píldora blancos con borde negro (activo en gris oscuro con texto
  blanco) y marcas de esquina en negro/blanco de alto contraste.
  Selector manual Pantalla: Auto / Color / Blanco y negro, guardado
  en los ajustes.
