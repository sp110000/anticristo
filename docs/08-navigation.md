# 08 · Navegación

`MainScreen` (`lib/main.dart`) tiene cuatro secciones: **Chat**, **Code**, **Fuentes** y
**Ajustes**. Desde 900 px de ancho van en un menú lateral con las conversaciones recientes;
por debajo, en una barra inferior. Cada sección conserva su estado al cambiar a otra.

Las pantallas se abren en un `Navigator` interior, así que el menú lateral sigue a la vista.

```mermaid
flowchart LR
    M[MainScreen] --> C[Conversaciones] --> CH[ChatScreen]
    M --> CO[CodeScreen] --> SE[SeguridadScreen]
    M --> F[KnowledgeScreen] --> CU[CuadernoScreen]
    CH -->|cita| DO[DocumentoScreen]
    M --> A[SettingsScreen] --> MO[MisModelosScreen]
    A --> ME[MemoriaScreen]
    A --> AV[AvisoLegalScreen]
    CH --> I[ImagenesScreen]
    A --> I
```

- Se navega con `Navigator.push(MaterialPageRoute(...))`. No hay rutas con nombre.
- Un archivo compartido desde otra app o soltado en la ventana va a Fuentes. Con un chat abierto no se sale de él.
- Lo que una plataforma no puede hacer no aparece: Imágenes, por ejemplo, solo está donde se compiló su motor.

## Mi LILI y Ajustes

`SettingsScreen` tiene dos pestañas: **Mi LILI** (mapa de actividad, memoria y la cara de puntos,
`widgets/mosaico_lili.dart`) y **Ajustes**. El menú abre una u otra. Todo lo que se abre desde ahí usa
`PaginaPanel`, `GrupoPanel` y `FilaPanel` (`widgets/panel.dart`): una pantalla nueva también. La actividad
sale de las conversaciones guardadas en el equipo; no se registra nada aparte.
