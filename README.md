# MAI
Proyecto de prácticas de DGP y MDA

## Documentación de la API

**La documentación de la api se puede encontrar aquí (el enlace cambiará cada vez que cambie la api):** https://registry.scalar.com/share/apis/j5WYWzrpDwvclrANJqdJI

Para iniciar la API, ejecuta desde la raíz del proyecto:

```bash
cargo run --manifest-path api/Cargo.toml
```

Cuando el servidor esté ejecutándose, abre en el navegador:

<http://localhost:3000/docs>

Esta ruta muestra la documentación interactiva de la API generada a partir del
esquema OpenAPI.

## Diagramas

La arquitectura y los flujos de interacción están documentados por área en
[`doc/diagramas/auth`](doc/diagramas/auth) y
[`doc/diagramas/users`](doc/diagramas/users).
