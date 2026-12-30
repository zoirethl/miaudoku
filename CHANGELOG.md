# Changelog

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
- Botones redondeados estilo píldora kawaii dibujados a mano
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
