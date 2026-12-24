# AEM Author y WKND en Render

## Backend Java de prueba en la misma instancia

Nginx escucha en `PORT` (10000 en Render) y dirige `/api` y `/api/*` al proceso Java
independiente en `127.0.0.1:8081`. Todas sus rutas devuelven `Hello World` como texto.
La raíz muestra el índice del laboratorio. El acceso a Author es
`/aem-author/` y Nginx quita el prefijo antes de enviar la solicitud a AEM en 8080.
Las rutas absolutas generadas por AEM (por ejemplo `/libs/`, `/content/` y
`/editor.html`) siguen disponibles y pueden aparecer sin prefijo al navegar.
El prefijo no aísla las cookies ni restringe el acceso a Author. Usá otro origen
para aplicaciones que no sean de confianza.

- AEM: https://ariel-becker-demo-lab.onrender.com/aem-author/
- Java: https://ariel-becker-demo-lab.onrender.com/api/hello

Para sumar otra aplicación, incluí los archivos en la imagen y agregá una ruta
específica a `deploy/nginx.conf.template`. Por ejemplo, si el frontend se compila
con base `/tienda/` y su API escucha en el puerto interno 3000:

```nginx
location = /tienda { return 308 /tienda/$is_args$args; }
location ^~ /tienda/api/ { proxy_pass http://127.0.0.1:3000/api/; }
location ^~ /tienda/ { root /opt/frontends; index index.html; }
```

Los archivos irían en `/opt/frontends/tienda/`. Incorporá el proceso de la API
al arranque y supervisión en `deploy/start-services.sh`. El ejemplo no está activo.

El proxy abre el puerto público de inmediato para que Render lo detecte. El backend
queda disponible mientras AEM completa su primer arranque (puede tardar varios
minutos). Si uno de los tres procesos termina, se detienen los demás para permitir
el reinicio del contenedor. El backend tiene un heap máximo de 64 MB y no requiere
un servicio nuevo.

Demo con AEM Cloud SDK `2026.2.24464` y WKND Sites `4.0.4`. El Dockerfile descarga el paquete oficial de Adobe, verifica su SHA-256 y lo deja en `crx-quickstart/install` para que Author lo instale al arrancar. El paquete incluye el contenido de muestra.

## Desplegar

- En el servicio existente `ariel-becker-demo-lab`, usá **Manual Deploy → Deploy latest commit** para reconstruir desde `main`.
- Para una instancia nueva, importá el repositorio como **Blueprint** en Render. Cambiá el nombre del servicio si ya existe uno con ese nombre. El Blueprint usa un plan pago de 2 CPU y 4 GB de RAM.
- Cuando finalice la instalación de paquetes, iniciá sesión en Author y abrí `/content/wknd/us/en.html` o buscá **WKND Site** en **Sites**. El primer arranque puede tardar varios minutos.

El servicio tiene URL pública y almacenamiento efímero. Los cambios hechos en Author pueden perderse al reiniciar o redesplegar. El paquete WKND se incluye en cada build.

[Release oficial de WKND](https://github.com/adobe/aem-guides-wknd/releases/tag/aem-guides-wknd-4.0.4) · [Blueprints de Render](https://render.com/docs/infrastructure-as-code)

## Paquete de la aventura adicional

El build genera e instala `wknd-demo-adventure-1.0.0.zip`. La copia **Bali Surf Camp — Demo** aparece en la pestaña **All** de [Adventures](https://ariel-becker-demo-lab.onrender.com/aem-author/content/wknd/us/en/adventures.html).

Para producir el ZIP por separado, descargá `aem-guides-wknd.all-4.0.4.zip` del release oficial y ejecutá:

```sh
python3 content-package/build.py aem-guides-wknd.all-4.0.4.zip wknd-demo-adventure-1.0.0.zip
```

El paquete requiere el contenido de muestra de WKND 4.0.4 y su filtro abarca solo `/content/wknd/us/en/adventures/bali-surf-camp-demo`.
