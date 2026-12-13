# Aprender la arquitectura (para repasar)

> Apuntes de estudio, escritos según los vamos trabajando. Las líneas de código
> citadas están comprobadas sobre `develop` el 13-nov-2026. El detalle técnico
> completo vive en [ARQUITECTURA.md](./ARQUITECTURA.md); este documento es para
> **entenderlo y poder contarlo**.

---

## 1. Cómo está hoy: tres piezas y dos bases de datos

```
                 ┌──────────────────────────┐
  Navegador ───▶ │ React (src/)             │
                 │  componentes             │  ← no saben de dónde salen los datos
                 │      │                   │
                 │  src/services/  ◀── la ÚNICA puerta a los datos
                 └──────┬──────────┬────────┘
                        │          │
           (directo)    │          │  HTTP
                        ▼          ▼
                 ┌──────────┐  ┌──────────────────┐
                 │ Firebase │  │ API Java         │
                 │ Auth +   │  │ Spring Boot      │
                 │ Firestore│  │ (backend/)       │
                 └──────────┘  └────────┬─────────┘
                 usuarios, familias,    ▼
                 PUNTOS, privilegios ┌────────┐
                                     │MongoDB │ tareas personalizadas
                                     └────────┘
```

**Tres ideas clave**

1. **Dos bases de datos a propósito.** La app nació sobre Firebase y se está
   migrando a Java **dominio a dominio**. Las tareas personalizadas ya están en
   Mongo; el resto sigue en Firestore. Migrar por partes evita romper todo de golpe.
2. **`src/services/` es la frontera.** Los componentes piden "dame las tareas" y
   no saben si contesta Firestore o Java (patrón *adaptador*, arquitectura hexagonal).
3. **Consecuencia práctica:** hacen falta tres cosas levantadas (React, API Java y
   Mongo). Si solo arrancás React, todo se ve pero crear tareas no guarda.

---

## 2. La capa de servicios (service layer)

### El problema

Si cada componente hablara directo con Firestore:

```tsx
// ❌ dentro de un componente
const snap = await getDocs(collection(db, "privileges"));
```

…el día que los privilegios pasan a Java hay que reescribir **cada componente**
que los use. Y cada componente conoce detalles que no le importan (nombre de la
colección, librería, cómo se arma la consulta).

### La solución

Una carpeta de funciones que son **la única puerta a los datos**:

```
Componente ──"dame los privilegios"──▶ Servicio ──▶ Firestore / Java / lo que sea
           ◀──────── Privilege[] ─────
```

El componente pide **qué** quiere; el servicio sabe **cómo** conseguirlo.

### En el código

- `src/services/privilegesService.ts` ofrece funciones con nombres de negocio
  (`fetchPrivileges`, línea 19; `redeemPrivilege`, línea 162). Por dentro usa
  Firestore (`collection(db, "privileges")`, línea 21).
- `src/components/dashboard/PrivilegeManagement.tsx:27` solo importa la función.
  No sabe que existe Firestore.
- `src/services/customTaskService.ts` ofrece lo mismo (`getTasksByFamily`), pero
  por dentro hace `fetch()` a la API Java (línea 71). Para el componente es igual.

> **En una frase:** la capa de servicios separa *qué datos necesita la pantalla*
> de *dónde y cómo se guardan*. Es un enchufe: la lámpara no sabe si la luz viene
> de una placa solar o de la red.

### Ejercicio resuelto: migrar los privilegios a Java

- ✏️ **Se cambia** `src/services/privilegesService.ts`: de Firestore a HTTP,
  copiando la forma de `customTaskService.ts`.
- 🚫 **No se tocan** los 4 componentes que lo usan: `PrivilegeManagement`,
  `TaskPrivilegeManager`, `RewardTracker` y `ChildView`.
- **Condición:** el *contrato* no cambia. Mismos nombres de función, mismos
  parámetros, misma forma de respuesta.
- En el backend sí hay trabajo nuevo: una carpeta `privilege/` como `task/`.

*Entrevista:* "I isolated data access behind a service layer, so migrating a
domain from Firestore to my Java API meant rewriting one adapter, with zero
changes to the UI components."

---

## 3. El backend Java: tres capas

### El viaje de una petición

```
customTaskService.ts ──HTTP──▶ TaskController ──▶ TaskService ──▶ TaskRepository ──▶ MongoDB
   (frontend)                  "la ventanilla"    "las reglas"    "el almacén"
                                        └──────── todos manejan ────────┘
                                                Task (el dominio)
```

Analogía del **restaurante**: el camarero (Controller) toma el pedido, la cocina
(Service) decide cómo se hace, la despensa (Repository) guarda los ingredientes.
El camarero no cocina y la cocina no atiende mesas.

### Las capas (`backend/src/main/java/es/cookyourweb/points/task/`)

**1. `TaskController`: la ventanilla HTTP.** Traduce de HTTP a Java y vuelta. Sin lógica.

```java
@RequestMapping("/api/tasks")                 // línea 22
@PostMapping                                   // línea 45
public Task crear(@Valid @RequestBody Task nueva) {
    return service.crear(nueva);
}
```

`@Valid` rechaza datos mal formados **antes** de llegar a la lógica.

**2. `TaskService`: las reglas de negocio.**

```java
public Task crear(Task nueva) {
    Instant ahora = Instant.now(clock);                  // la hora la pone el servidor
    return repository.save(nueva.creada(null, ahora));   // línea 44
}
public void borrar(String id) {
    if (!repository.existsById(id)) throw new TaskNotFoundException(id);
    ...
}
```

**3. `TaskRepository`: el acceso a Mongo.** Una interfaz **sin código**:

```java
public interface TaskRepository extends MongoRepository<Task, String> {
    List<Task> findByFamilyId(String familyId);   // Spring escribe la consulta por el NOMBRE
}
```

**4. `Task`: el dominio.** Un `record` **inmutable**: no se modifica, se crea
una versión nueva (`creada(...)`, `actualizadaDesde(...)`). Nadie la cambia por
accidente a mitad del camino.

### Lo que lo rodea

- `web/ManejadorDeErrores`: convierte `TaskNotFoundException` en un **404** limpio.
- `config/ClockConfig`: el reloj **se inyecta**; en los tests se pasa una hora fija.
- `config/CorsConfig`: solo acepta llamadas desde el puerto 5173 (el frontend).

### Cómo encaja con el frontend

| Frontend | Backend | Idea |
|---|---|---|
| componente | Controller | quien habla con el "exterior" |
| `src/services/` | Service + Repository | quien sabe de datos |
| — | `Task` (record) | el contrato de lo que viaja |

**Organizado por feature** (`task/`), no por tipo (`controllers/`, `services/`):
*Screaming Architecture*, la carpeta grita de qué va la app. Migrar privilegios =
crear `privilege/` con los mismos 4 ficheros.

**Lo que falta:** no hay **Spring Security**. Hoy cualquiera que conozca la URL
puede crear o borrar tareas. Va antes de publicar la API.

---

## 4. Hacia dónde vamos: AWS

```
React ──▶ CloudFront + S3          (la web, servida desde la CDN)
  │
  ├──▶ API Gateway ──▶ Lambda (API Java en Docker, desde ECR) ──▶ Mongo Atlas
  │      (comprueba el token de Firebase)
  │
  └──▶ Panel Angular ──▶ KPIs en JSON
                             ▲
Firestore ──(cada noche)──▶ Lambda ──▶ S3 ──▶ Glue + Athena (SQL)
            weeklyTasks       IDs seudonimizados    4 vistas de KPIs
```

- La API Java va dentro de un contenedor Docker y **Lambda la ejecuta solo
  cuando alguien llama**: céntimos al mes, no 30 €.
- Mongo pasa a **Atlas**: el mismo Mongo, gestionado y gratis.
- La **capa de datos** es lo que justifica AWS: el histórico semanal se guarda y
  nadie lo lee ([AWS-JUSTIFICACION.md](./AWS-JUSTIFICACION.md)). Cada noche se
  copia a S3 sin nombres de menores y se consulta con SQL. La analítica **nunca
  toca la base de la app**.

### 4.1 Quién entra en AWS y con qué llave (paso A, 12-dic-2026)

**El problema.** Una cuenta de AWS es una tarjeta de crédito con API. Si
alguien entra con la identidad equivocada, puede crear servidores caros o
borrarlo todo. Por eso hay que separar **quién es dueño** de **quién trabaja**.

**Las identidades, de más poder a menos:**

| Identidad | Qué es | Ejemplo de la vida real | Cuándo se usa |
|---|---|---|---|
| **Root** (usuario raíz) | El correo con el que se creó la cuenta clásica. Puede todo, incluso cerrarla | La escritura de la casa | Casi nunca. En esta cuenta **no hay un root al que se pueda entrar** |
| **Builder ID dueño** | Identidad personal de AWS. En la nueva experiencia de *proyectos* (`settings.aws.com`) es la **dueña del proyecto** | La dueña de la casa | Solo para cambios de cuenta (facturación, equipo) |
| **IAM Identity Center** | El «portal de acceso»: entras y asumes un **rol** con permisos concretos | La llave del portero, que abre lo que toca | **El día a día** |
| **Rol IAM** | Un sombrero de permisos que se **asume** por un rato; no tiene contraseña | Una tarjeta de visita que caduca | Lo usan la CLI, CloudShell y, en el paso C, GitHub |
| **Usuario IAM con claves** | Usuario con *access keys* que **no caducan** | Una copia de la llave que alguien pierde | **Nunca** en este proyecto |

**Cómo comprobar quién soy** (lo primero que hay que hacer siempre):

```bash
aws sts get-caller-identity --query Arn --output text
# arn:aws:sts::<cuenta>:assumed-role/AccountFullAccessRole/...
#                       ^^^^^^^^^^^^ es un rol asumido: bien. Si dijera :root, mal.
```

**Lo que hicimos en el paso A:**

1. **No usar la identidad dueña en el día a día**: se trabaja con un rol.
2. **MFA en la identidad dueña**: TOTP (Google Authenticator) en el Builder ID.
   Además, ese Builder ID inicia sesión con Google, y Google tiene la
   verificación en dos pasos: **la cuenta de Google es la llave de verdad**.
   Elegimos TOTP en el móvil y no passkey porque funciona desde los dos Mac.
3. **Una alarma de gasto**: el AWS Budget `teenage-points-5usd`, de 5 $/mes,
   avisa por correo al 20 % (1 $) y al 80 % (4 $).
4. **La trampa de los créditos**: por defecto, Budgets **resta los créditos**,
   así que en una cuenta con créditos el gasto sale siempre 0 $ y los avisos
   no saltan nunca. Se arregla con `IncludeCredit=false`.
5. **Lo que frena de verdad el gasto**: Budgets solo **avisa**. La barrera dura
   es el **plan gratuito**: nunca se pulsa «Plan de actualización». Los *Spend
   Limits* de los proyectos sí pausan los recursos, pero solo existen en el plan
   de pago.

**Cómo obtiene llaves la terminal del Mac** (paso B): con `aws login`, que
reutiliza la sesión de la consola y deja **credenciales temporales** que se
renuevan solas.

```bash
aws login --profile teenage --region eu-north-1   # abre el navegador y lo apruebas
AWS_PROFILE=teenage terraform plan
```

Por qué no `aws configure sso`: el portal de esta cuenta de proyecto no da
roles por SSO («User not authorized for this Identity Center instance»).
Por qué no `aws configure` con *access keys*: son llaves que no caducan.

> Frase: *«I never use the owner identity day to day. I work through an assumed
> role with short-lived credentials, the owner has MFA, and there are no
> long-lived access keys anywhere.»*

### 4.2 Terraform y su memoria: el estado (paso B)

**El problema.** Terraform compara **el plano** (los ficheros `.tf`) con **lo
que existe** en AWS. Para saber «lo que existe» guarda una memoria: el
**estado**. Si el estado vive solo en un Mac, el otro Mac y GitHub Actions no
saben qué hay en AWS, y pueden duplicar o romper cosas.

**La solución.** El estado vive en un **bucket de S3** (`infra/bootstrap/`):

| Protección | Por qué |
|---|---|
| Versionado | Si el estado se estropea, se vuelve a la versión anterior |
| Cifrado AES256 (SSE-S3) | Ilegible sin permiso. Gratis; KMS costaría 1 $/mes por clave |
| Bloqueo de acceso público | Nadie de fuera lo lee |
| Las versiones viejas se borran a los 90 días | El coste no crece |
| `prevent_destroy` | Terraform se niega a borrarlo por error |
| `use_lockfile` (en el backend) | Un candado: nunca escriben dos a la vez |

**El huevo y la gallina.** El bucket del estado lo crea Terraform, pero
Terraform necesita el bucket para guardar su estado. Por eso `bootstrap/`
guarda **su propio** estado en local (ignorado en git), y todo lo demás usa el
bucket.

**El ciclo de siempre**: `fmt` → `validate` → `plan -out=...` → leer el plan
(`+` crea, `~` cambia, `-` borra) → `apply` **del fichero del plan**, solo con
un sí.

> Frase: *«State lives in a versioned, encrypted, private S3 bucket with
> lockfile locking. I always apply a saved plan, so what runs is exactly what
> was reviewed.»*

### 4.3 GitHub Actions entra en AWS sin llave guardada: OIDC (paso C)

**El problema.** Para desplegar, GitHub Actions tiene que entrar en AWS. Lo
viejo era guardar una *access key* en los secrets: una llave que **no caduca**.
Si se filtra, entra cualquiera hasta que alguien se dé cuenta.

**La solución, como una pulsera de festival.** En la puerta no te dan una llave
del recinto: te ponen una pulsera que vale **por hoy** y **solo para tu zona**.

1. Cada vez que corre un workflow, GitHub le da un **token firmado** que dice
   «soy el repo `cookyourweb/teenage-points-system`, rama `develop`». Ese dato
   va en el campo `sub`.
2. AWS comprueba la firma con el **proveedor OIDC**: la boletería que reconoce
   las pulseras de GitHub.
3. Si el `sub` coincide **exacto** con la **política de confianza** del rol, AWS
   entrega credenciales que duran **una hora**.

| Pieza (`infra/github-oidc/`) | Qué hace |
|---|---|
| `aws_iam_openid_connect_provider` | AWS confía en los tokens de GitHub |
| `aws_iam_role` + confianza | Quién puede ponerse el rol: este repo, rama `develop`, `StringEquals` |
| 0 políticas de permisos | Hoy solo puede decir «quién soy». Cada paso suma lo justo |
| Secret `AWS_ROLE_ARN` | Qué rol pedir. No es una llave: sin token firmado no sirve |

**El error clásico**: copiar `StringLike` con `repo:mi-repo:*`. Así entra
cualquier rama o PR del repo. Hay un test que lo prohíbe.

> Frase: *«CI authenticates to AWS with GitHub's OIDC token: short-lived
> credentials, a trust policy pinned to one repo and branch, no long-lived keys
> anywhere.»*

---

## 5. Conceptos sueltos (se van sumando)

**Síncrono o asíncrono.** ¿Lo que viene después necesita el resultado?
- **Síncrono** si el resultado decide lo que pasa (validar, bloquear, inyectar datos).
- **Asíncrono** si es un efecto lateral (anotar, copiar, avisar).
- Al pasar a asíncrono pierdes: poder bloquear, ver los fallos y el orden (carreras).
- Regla corta: **si es un guardia, síncrono; si es un escriba, asíncrono.**

**Condición de carrera.** Dos procesos corren a la vez y el resultado depende de cuál llega primero.
- Ejemplo real (bug conocido, 14-nov): `createUserWithEmailAndPassword` inicia sesión en el acto
  (`Signup.tsx:72`), la app salta al panel y `Dashboard.tsx:72` busca `usuarios/{uid}` **antes**
  de que el alta lo cree (`Signup.tsx:87`) → "No se encontró el documento del usuario"; un instante
  después recarga bien.
- Con red rápida a veces no se ve; con red lenta, siempre. Por eso "a mí me funciona" no prueba nada.
- Arreglo bueno (sesión 2): el panel pregunta "¿quién soy?" (`/api/me`) y distingue "creándose" de
  "sin familia". Un `setTimeout` taparía el síntoma, no la causa.

**Reglas de seguridad: denegar por defecto (fail-closed).** La última regla de `firestore.rules`
es `allow read, write: if false` para todo. Una colección nueva queda **cerrada** hasta que alguien
decide quién la toca. Lo contrario (abrir por defecto) deja agujeros por olvido.

**El nombre de la colección se compara letra por letra.** La regla decía `privilegios` y el código
usaba `privileges`: para Firestore son dos colecciones distintas, así que `privileges` caía en el
"denegar por defecto" y la pantalla no funcionaba.

**Firestore no filtra por vos.** Si pedís "todos los privilegios", no te devuelve "solo los tuyos":
**rechaza la consulta entera**. La consulta tiene que probar de entrada que solo pide lo permitido
(`where("familyId", "==", miFamilia)`).

**Libro de registro (append-only).** `privilegeHistory` se puede crear pero nunca modificar ni
borrar: un canje pasó y queda escrito. Si hay un error, se anota un movimiento nuevo que lo corrige.
Como un extracto del banco.

**Probar reglas con el emulador.** `npm run test:rules` levanta un Firestore falso en local y
comprueba cada regla (permite / deniega) sin tocar producción. Corre también en CI en cada push.

**JWT (el token de Firebase).** Un texto en tres partes: cabecera, datos (`sub` = el `uid`, `iss`, `aud`,
`exp`) y firma. Cualquiera puede **leerlo**; solo Google puede **firmarlo**. El servidor no pregunta a
Firebase en cada petición: comprueba la firma con las claves públicas de Google (el **JWKS**).

**Qué valida la API y por qué** (`backend/.../config/TokenFirebase.java`):
- **Firma RS256** con el JWKS de Google → nadie puede fabricar un token.
- **`iss` y `aud` = nuestro proyecto** → Google firma con las mismas claves los tokens de TODOS los
  proyectos de Firebase; sin esto, un token de la app de otro valdría aquí.
- **`exp`** → un token robado caduca en 1 hora.
- **`alg=none`** es un ataque clásico: un token "sin firma" que algunas librerías aceptaban. Aquí se rechaza.

**Resource server.** La API no tiene login ni sesión: solo recibe un token en la cabecera
`Authorization: Bearer ...` y decide. Sin token → **401** ("¿quién sos?"). Con token pero sin derecho → **403**.

**Un bug que solo se ve con el servidor de verdad.** Con `denyAll()` al final de la cadena, Spring Security
también bloqueaba la página interna de errores (`/error`): un JSON mal formado salía como 403 en vez de
400. Los tests con MockMvc (servidor simulado) no lo vieron; un test que arranca el servidor real sí.

**Sesión en un solo sitio (`AuthProvider`).** Antes había cuatro formas de preguntar "¿hay sesión?". Ahora
una, con estados explícitos (`cargando`, `anonimo`, `autenticado`) y el perfil **observado en vivo**
(`onSnapshot`): el panel ya no lee el usuario una vez, reacciona cuando el dato aparece. Así se cerró la
carrera del alta.

**Autenticación ≠ autorización.** Autenticación: ¿quién sos? (el token, sesión 2). Autorización: ¿qué
podés tocar? (la membresía, sesión 3). Una API con solo la primera deja a cualquier cuenta leer todo.

**404 y no 403 entre familias.** Un 403 ("no tenés permiso") le confirma a un extraño que esa familia o esa
tarea **existe**. Un 404 no le dice nada. Por eso una tarea ajena y una inexistente responden lo mismo.
El 403 queda para papeles dentro de la misma familia.

**No fiarse del navegador.** `POST /api/membresias/yo` no acepta un `familyId` del cliente: la API lee en
Firestore, **con el token de la propia persona**, su `usuarios/{uid}`. Es seguro porque las reglas
(sesión 1) impiden apuntarse a una familia ajena y cambiar `familyId` después.

**Índice único = la regla vive en la base de datos.** `(uid, familyId)` único: aunque dos pestañas pidan
la membresía a la vez, Mongo rechaza la segunda. Se crea al arrancar en un hilo aparte, para que la API
siga arrancando con Mongo caído (si estaba caído, no hay índice hasta reiniciar).

**Testcontainers.** Un test levanta un Mongo de verdad en Docker, arranca la API y recorre las cinco rutas
con una segunda cuenta. Los mocks no ven lo que solo pasa con la base de datos real (como el índice).

**Idempotente.** Repetir la operación da el mismo resultado: `/yo` llamado dos veces deja una sola membresía.

**Derecho de supresión (RGPD art. 17).** Si una familia pide la baja, hay un mes para borrar **todos** sus
datos, repartidos en Mongo, Firestore y Auth. Para eso está `npm run baja:familia` (`docs/BAJA-DE-FAMILIA.md`).

**Ensayo por defecto (*dry run*).** Una operación irreversible primero **muestra** lo que haría; borrar exige
decirlo explícitamente (`--confirmar`). Un error de tipeo nunca confirma.

**Orden de borrado = poder retomar.** Se borra al final el documento `familias/F`, que es el **ancla**: si el
script se corta, al volver a correrlo lo encuentra y termina el trabajo (idempotente). Borrar el ancla
primero dejaría restos imposibles de localizar.

**Lista blanca.** El script se niega a borrar cualquier colección que no esté en una lista explícita: el
catálogo común (`tareas`, `recompensas`, FAQs) no se puede tocar ni por error.

**Credenciales sin fichero de clave.** En vez de descargar una clave de cuenta de servicio (un secreto que
puede filtrarse), la dueña inicia sesión con `gcloud auth application-default login`.

**Configuración que miente en silencio.** Una URI de Mongo sin nombre de base usa la base `test` sin avisar:
el script vería 0 datos y podría tomar a alguien de otra familia por propio. Por eso valida la configuración
**antes** de conectar y se niega a arrancar si algo no cuadra.

### Sesión 4: descubrir los colores del hijo

**Puerto y adaptador.** `ContenidoMetodoPort` dice *qué* contenido hace falta (colores, afirmaciones y a qué
color apunta cada una); `ContenidoFicticio` es el adaptador de hoy, en memoria y con todo marcado
`[FICTICIO]`. Cuando llegue el contenido real del curso, otro adaptador leerá Firestore y nada más cambia.

**Función pura y determinista.** `TipoService.perfil` no tiene reloj, red ni modelo: las mismas respuestas
dan siempre el mismo perfil. Se prueba entera sin mocks y su resultado se puede explicar.

**Perfil, no etiqueta.** El hijo puede ser una mezcla: cada color se mide por separado (nada / algo / mucho)
con afirmaciones de frecuencia. Si cada pregunta obligara a elegir un color, las respuestas sumarían
siempre lo mismo y "mucho rojo y mucho amarillo a la vez" sería imposible.

**El adulto decide.** El perfil orienta; el adulto marca los colores que reconoce y, si quiere, el principal.
Cada adulto elige por separado y, si no coinciden, la pantalla lo muestra sin elegir por ellos.

**Por qué el mapa no sale del servidor.** Qué afirmación apunta a qué color es contenido del método. Se
filtraba por tres canales que hubo que cerrar uno a uno, cada uno con su test: el **id** (`rojo-1`), el
**orden** (siempre el mismo ciclo de colores) y el **texto** ("para el color rojo"). Límite declarado: como la
función es determinista, 10 peticiones bien elegidas permiten deducirlo igual; hay que decidir qué hacer
**antes** de cargar el contenido real.

**Contenido ficticio.** Mientras no esté el curso, todo texto inventado lleva `[FICTICIO]` y un test falla si
falta: así nada del método entra al repo público por accidente.

**Chat guiado antes que chat con IA.** Una afirmación por mensaje con tres botones da sensación de
conversación sin meter el modelo antes de tiempo; el chat con IA (sesión 5) se apoyará en esta pantalla.
