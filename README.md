# 🚢 ComposeDeck

Una aplicación de escritorio ligera y rápida para gestionar proyectos de **Docker** y **Podman** a través de sus archivos `docker-compose.yml`. Diseñada especialmente para desarrolladores en Linux que buscan levantar, monitorear y apagar sus entornos locales con un solo clic, sin perderse en la terminal.

---

## ✨ Características Principales

- **Agnóstico del Motor:** Soporte nativo para elegir entre Docker o Podman.
- **Dashboard Visual:** Organiza tus proyectos locales como accesos directos en una cuadrícula limpia.
- **Control Total:** Ejecuta comandos `up -d`, `stop`, y `down` directamente desde la interfaz.
- **Logs en Tiempo Real:** Visor integrado para monitorear la salida de cada servicio activo.

---

## 📚 Documentación

Toda la documentación técnica y guías de uso se encuentran en el directorio `/docs`. Selecciona un tema para explorar:

1. [Instalación y Compilación](./docs/installation.md) - Cómo levantar el proyecto localmente.
2. [Arquitectura del Proyecto](./docs/architecture.md) - Estructura interna y ejecución de comandos del SO.
3. [Guía de Uso](./docs/usage.md) - Cómo agregar tu primer archivo `.yml` y gestionar servicios.

---

## 🛠️ Stack Tecnológico

- **Framework:** Flutter (Desktop para Linux)
- **Lenguaje:** Dart
- **Integración:** Ejecución de subprocesos nativos (`Process.run`)

---

## 🤝 Contribuciones

Las contribuciones son bienvenidas. Si tienes una idea para mejorar la herramienta, siéntete libre de hacer un fork del repositorio y abrir un Pull Request.
