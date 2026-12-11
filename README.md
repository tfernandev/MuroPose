# MuroPose

Prototipo Godot 4.6 (renderer Mobile, física Jolt): el muñeco está en la punta
de un muelle sobre el mar; una pared sale del agua y avanza con un agujero con
forma de pose. Ponelo en esa pose antes de que llegue o lo tira al agua.

## Controles

| Acción | Teclado | Celular |
|---|---|---|
| Brazo izquierdo (abajo → cruz → arriba → codo → jarra) | A / ← | botón izquierdo |
| Piernas (parado → abierto → agachado) | S / ↓ | botón del medio |
| Brazo derecho | D / → | botón derecho |
| Cambiar skin (Madera, Robot, Neón, Rayas; se guarda) | K | botón "Skin" arriba |

3 vidas; cada pared pasada suma y la siguiente viene más rápido.

## Cómo está armado

- `blender/build_character.py` genera el muñeco en Blender (esqueleto de 13
  huesos, piezas rígidas colgadas de cada hueso) y exporta `assets/muneco.glb`:

  ```
  blender --background --python blender/build_character.py -- assets/muneco.glb blender/muneco.blend
  ```

- `scripts/pose_rig.gd`: cada pose define dirección y eje de flexión por hueso;
  codos y rodillas doblan sobre un solo eje. También calcula la silueta 2D.
- `scripts/wall.gd`: el agujero se recorta con CSG a partir de la silueta de la
  pose objetivo (más 7 cm de holgura).
- `scripts/ragdoll.gd`: al chocar, el muñeco pasa a cuerpos rígidos (colisiones
  primitivas precalculadas: crear el ragdoll tarda ~5 ms); codos y
  rodillas son `HingeJoint3D` con límites anatómicos (signo de bisagra de Jolt
  verificado en el test), el resto `ConeTwistJoint3D`.
- `blender/build_props.py` genera palmeras, islas y boyas low-poly → `assets/props.glb`.
- `scripts/looks.gd`: texturas procedurales (NoiseTexture2D sin costuras) y skins.
- `shaders/water.gdshader` (olas, espuma, fresnel) y `shaders/planks.gdshader`
  (tablones del muelle), sin depth/screen texture para que anden en mobile.
- Animaciones procedurales en `pose_rig.gd`: respiración y mirar alrededor,
  salto con brazos arriba al pasar, caída desde el cielo con aplastón al
  reaparecer. La pared sale del agua y se hunde; la cámara sigue la caída.
- Agua: cada pieza del ragdoll flota (empuje + arrastre) y salpica al entrar
  (partículas CPU + anillo de espuma).
- `scripts/main.gd`: mapa, juego, HUD y cámara.

## Tests

```
godot --headless --path . -s tools/test_game.gd      # silueta (75 poses) + ragdoll + flotación
godot --path . -s tools/capture.gd -- <carpeta>      # juega solo y saca capturas
godot --path . -s tools/bench_fall.gd                # mide el costo del choque (ragdoll + salpicadura)
```
