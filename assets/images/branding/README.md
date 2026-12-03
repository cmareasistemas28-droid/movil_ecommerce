# Logo CIBER-MAX

`ciber_max_logo.jpg` es la imagen original proporcionada por el usuario (2816 × 1536), conservada sin redibujar el logo ni cambiar sus colores.

Las versiones PNG de Android e iOS derivan de este mismo archivo mediante escalado proporcional. El recurso cuadrado de Android 12 incorpora márgenes para mantener el contenido dentro de la máscara del sistema.

La propiedad y los permisos de marca corresponden al titular del logo.

`app_icon.png` contiene el símbolo CM tomado del original, centrado en un lienzo cuadrado blanco y escalado proporcionalmente. No se redibuja el símbolo ni se cambian sus colores. El nombre de la marca permanece en la etiqueta de la aplicación.

Para regenerar los íconos de instalación de Android/iOS desde Windows:

```powershell
./tool/generate_app_icon.ps1
dart run flutter_launcher_icons
```

`flutter_launcher_icons.yaml` mantiene los tamaños nativos y la variante adaptativa de Android. Estos recursos son independientes del splash y del logo dentro de la aplicación.
