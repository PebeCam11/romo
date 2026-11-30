# ROMO: reservas y despacho de grúas

ROMO es un sistema completo para reservar servicios de grúa y despacharlos a los operadores. Los clientes reservan desde un portal web. Los administradores gestionan la flota, los operadores y la agenda. Los operadores atienden cada servicio desde una app móvil con GPS.

| Carpeta | Contenido | Tecnología |
|---|---|---|
| [`backend/`](backend) | API REST en Clean Architecture con 4 capas: Domain, Application, Infrastructure y API | .NET 10, Dapper, JWT con roles, rate limiting, Serilog, Docker |
| [`frontend/`](frontend) | Portal de clientes y panel de administración | Angular 21 (standalone, signals), SSR |
| [`mobile/`](mobile) | App para operadores: servicios asignados, GPS, navegación con Google Maps o Waze, inicio y fin de servicio | Angular 20 + Capacitor (Android) |

## Puntos destacados
- **Dos bases de datos:** el proveedor de datos se elige en la configuración, entre SQL Server (stored procedures con TVP) y PostgreSQL (funciones).
- **Despliegue:** la API corre en Docker sobre Azure Container Apps. El portal se publica en Azure Static Web Apps con GitHub Actions ([`.github/workflows`](.github/workflows)).
- **Seguridad:** JWT con autorización por rol en cada endpoint y rate limiting.
- **Operación en campo:** la app calcula distancias con la fórmula de Haversine y abre la navegación externa.

## Configuración local
Los secretos no forman parte del repositorio. Para correr la API en local:
1. Copia `backend/BackRomo.API/appsettings.Development.example.json` como `appsettings.Development.json`.
2. Completa la cadena de conexión, la clave JWT y la API key de Google Maps.

Cada carpeta tiene su propio README con las instrucciones de ejecución.

---
Desarrollado por **Henry Javier Pebe Reyes**.
