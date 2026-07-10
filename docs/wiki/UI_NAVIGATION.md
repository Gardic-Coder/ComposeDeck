# Arquitectura de la Interfaz de Usuario y Flujo de Navegación (`UI / Navigation`)

La capa de presentación de **ComposeDeck** está construida de forma puramente declarativa utilizando el framework **Flutter (Material 3)**. Su diseño visual sigue una estética minimalista orientada a herramientas de desarrollo en Linux, con un **modo oscuro nativo (`ThemeMode.dark`)** por defecto, fondos negros/grisáceos de alta tipografía y acentos vibrantes en verde neón y **Cyan (`Colors.cyanAccent`)**.

En este documento se documenta en profundidad la estructura de pantallas, jerarquía de widgets y el mapa de navegación entre las vistas principales de la aplicación.

---

## 1. Mapa General del Flujo de Navegación

La estructura de navegación jerárquica sigue un modelo de pila (`Navigator Stack`), donde el usuario inicia en un panel general o Dashboard y profundiza hacia el control y monitoreo en vivo de cada proyecto y contenedor:

```
+-------------------------------------------------------------------------+
|                          DashboardScreen                                |
|  (Ruta Raíz: / - GridView de Tarjetas de Proyectos con Indicadores LED) |
+-------------------------------------------------------------------------+
                                    |
            [Clic en Tarjeta Card: Navigator.push(ProjectDetailsScreen)]
                                    v
+-------------------------------------------------------------------------+
|                        ProjectDetailsScreen                             |
|  (Vista de Detalle: Botones Up/Stop/Down + Lista de Contenedores 'ps')  |
+-------------------------------------------------------------------------+
                                    |
          [Clic en Botón 'Logs': showModalBottomSheet(ContainerLogsModal)]
                                    v
+-------------------------------------------------------------------------+
|                         ContainerLogsModal                              |
|  (Modal Inferior: Consola Oscura Monoespaciada con Auto-Scroll y Tail)  |
+-------------------------------------------------------------------------+
```

---

## 2. Descripción Arquitectónica de las Pantallas

### 2.1 Pantalla Principal (`DashboardScreen`)

#### Ubicación del Archivo
`lib/ui/dashboard_screen.dart`

#### Propósito y Responsabilidades de Presentación
Es el punto de entrada principal de la aplicación (`Home`). Su objetivo es presentar al desarrollador una visión general, rápida y escaneable de todos los archivos `docker-compose.yml` registrados en el sistema, mostrando visualmente qué proyectos tienen servicios activos (`Up`) y cuáles están detenidos.

#### Componentes Visuales Clave
* **Barra Superior (`AppBar`):** Muestra el logotipo `ComposeDeck` acompañado del icono de tablero en acento Cyan, y un botón de acción rápida `Icons.refresh` para forzar un re-análisis del estado en vivo de los proyectos.
* **Botón Flotante (`FloatingActionButton.extended`):** Ubicado en la esquina inferior derecha con el texto *"Agregar Proyecto"*. Al presionarse, despliega el selector de archivos nativo de Linux (`FilePicker.pickFiles` con filtro para extensiones `.yml` / `.yaml`).
* **Diálogo de Selección de Motor (`_showEngineDialog`):** Al seleccionar un archivo YAML, aparece un modal `AlertDialog` que solicita al usuario elegir con qué motor administrar el proyecto (`Docker` o `Podman`).
* **Cuadrícula de Proyectos (`GridView.builder`):** Organiza los proyectos en tarjetas (`Card`) con ancho autoadaptable (`SliverGridDelegateWithMaxCrossAxisExtent`).

#### Estado Visual Dinámico de las Tarjetas (`Card`)
Las tarjetas del Dashboard reaccionan dinámicamente en tiempo real al resultado del chequeo asíncrono de contenedores (`_checkStatuses()`):

| Estado del Proyecto en Host | Color de Borde de Tarjeta | Resplandor / Gradiente | Círculo de Estado (Top Left) | Insignia Activa |
| :--- | :--- | :--- | :--- | :--- |
| **En Ejecución (`hasRunning = true`)** | Verde Neón (`Color(0xFF00E676)`) de `1.5px` | `LinearGradient` sutil en tonos verdes sobre el fondo | Verde Brillante (`Color(0xFF00E676)`) con `BoxShadow` luminoso | Insignia Verde **`[✓ N UP]`** mostrando contenedores activos |
| **Detendido (`hasRunning = false`)** | Gris Oscuro Tenue (`Colors.white12`) de `1.0px` | Sin gradiente (Fondo oscuro sólido del tema) | Gris Oscuro Mate (`Colors.grey[600]`) sin sombra | Oculta |
| **Consultando / Inicializando** | Gris Oscuro Tenue (`Colors.white12`) de `1.0px` | Sin gradiente | Gris Carbón (`Colors.grey[700]`) | Oculta |

---

### 2.2 Pantalla de Gestión de Proyecto (`ProjectDetailsScreen`)

#### Ubicación del Archivo
`lib/ui/project_details_screen.dart`

#### Propósito y Responsabilidades de Presentación
Proporciona el centro de mando operativo de un proyecto específico. Separa las operaciones del ciclo de vida en una barra superior de control inmediata e interactiva, y el monitoreo de los contenedores individuales en una lista central con opciones de inspección nativa.

#### Componentes Visuales Clave
* **Cabecera (`AppBar`):** Muestra el nombre de la carpeta raíz del proyecto, una insignia con el motor en uso (`DOCKER` o `PODMAN`) y un botón de actualización manual.
* **Barra de Control de Ciclo de Vida (`_buildActionBar`):**
  * Diseñada de forma adaptativa utilizando un widget `Wrap` (`crossAxisAlignment: WrapCrossAlignment.center`) para evitar desbordamientos horizontales al cambiar el tamaño de la ventana de Linux.
  * Contiene los tres botones de acción primarios:
    * **Up (-d):** Botón verde primario para iniciar el proyecto.
    * **Stop:** Botón ámbar para detener contenedores limpiamente.
    * **Down:** Botón rojo para eliminar servicios e infraestructuras.
  * Muestra un indicador giratorio (`CircularProgressIndicator`) acompañado del texto *"Ejecutando [Comando]..."* y deshabilita los botones mientras un comando se encuentra activo en segundo plano.
* **Lista de Contenedores (`_buildContainersList`):**
  * Presenta cada contenedor devuelto por la salida de `ps` dentro de una tarjeta (`Card`) con bordes coloreados según su estado (Verde si está en ejecución, Naranja/Gris si está detenido o en error).
  * Cada tarjeta despliega en columnas ordenadas:
    * **Nombre del Contenedor** (con icono de servicio e indicador LED).
    * **Servicio Compose** (`service`).
    * **Estado Exacto** (ej. `Up 2 hours`, `Exited (0)`).
    * **Puertos Mapeados** (ej. `0.0.0.0:8080->80/tcp`).
    * **Botón de Acción 'Logs':** Un botón `FilledButton.tonalIcon` con acento en Cyan que abre la vista modal de registros de ese contenedor.
* **Panel de Consola Nativa (`_showRawOutput`):**
  * Un cajón colapsable en la zona inferior (`Container` con altura de 180px y color negro puro `Color(0xFF0A0A0A)`) que permite al desarrollador ver la salida cruda exacta (`=== STDOUT ===` / `=== STDERR ===`) del último comando ejecutado.

#### Diálogo de Errores Estilizado (`_showErrorDialog`)
Cuando un comando de terminal como `Up (-d)` falla con un código de salida `exitCode != 0`, la UI interrumpe el flujo con un `AlertDialog` estilizado en tonos oscuros e iluminación en carmesí (`Color(0xFF1E1414)` / `Colors.redAccent`), mostrando:
* El código numérico de salida (`exitCode`).
* El extracto de error limpio en un área monoespaciada con barra de desplazamiento horizontal y vertical (`SingleChildScrollView` dentro de `BoxConstraints(maxHeight: 260)`).
* Opciones para cerrar la alerta o saltar directamente al panel inferior de salida nativa.

---

### 2.3 Modal de Registro y Logs (`ContainerLogsModal`)

#### Ubicación del Archivo
`lib/ui/project_details_screen.dart` (Widget `ContainerLogsModal` dentro de `showModalBottomSheet`)

#### Propósito y Responsabilidades de Presentación
Simula una terminal interactiva emergente dentro de la aplicación para revisar el comportamiento en tiempo real de un servicio individual sin abandonar la pantalla de administración.

#### Componentes Visuales Clave
* **Contenedor Modal de Gran Altura:** Ocupa el `86%` de la altura total de la ventana (`screenHeight * 0.86`) con bordes superiores redondeados y un indicador superior de arrastre.
* **Cabezal Superior (`Row` + `Wrap`):**
  * Utiliza un diseño elástico con `Expanded(Column(Wrap[...]))` en el título y un `Wrap` en las acciones laterales para impedir que textos largos (como nombres de contenedores complejos) desborden o corten la ventana (`overflow`).
  * Muestra el nombre del contenedor y una insignia del servicio al que pertenece.
  * **Controles Interactivos:**
    * **Botón Toggle 'Auto-Scroll':** Permite activar o desactivar un desplazamiento automático suave (`_scrollController.animateTo(maxScrollExtent)`) cuando se cargan nuevos logs.
    * **Botón 'Refrescar':** Vuelve a consultar la cola de los últimos 200 registros de forma inmediata.
    * **Botón 'Cerrar':** Descarta el modal inferior.
* **Cuerpo de Consola Oscura (`Container` + `ClipRRect`):**
  * **Barra Superior de Estilo macOS/Linux:** Muestra tres círculos de colores clásico (Rojo, Amarillo, Verde) seguidos de la cadena exacta del comando ejecutado (`bash - docker compose logs --tail 200 <servicio>`), acortada con `TextOverflow.ellipsis`.
  * **Área de Texto Monoespaciada (`SelectableText`):** Muestra el contenido devuelto en fuente `monospace` con altura de línea de `1.45` sobre un fondo negro puro (`Color(0xFF0A0A0A)`), permitiendo al usuario seleccionar y copiar texto o trazas de error al portapapeles.
