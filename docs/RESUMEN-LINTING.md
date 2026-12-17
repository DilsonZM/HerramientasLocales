# Linting en IntraEne — veredicto final verificado

## Resumen en una línea

`node --check` sobre `js/*.js` **+** extracción de `<script>` en `.aspx` es lo que
hay que implementar. `npm install` **sí funciona** (78 paquetes, 38 s, exit 0);
lo que falla es `npm run`, y solo por el `.cmd`. Los acentos exigen `-Encoding UTF8`.

---

## Correcciones cruzadas (medidas, no opinadas)

| Afirmación | Veredicto | Evidencia |
|---|---|---|
| `2>$null` oculta el mensaje | ✅ Correcto | `2>$null` → 0 líneas; `2>&1` → 9 líneas |
| `[\s\S]` necesario para multilínea | ✅ Correcto | `(.*?)` no cruza `\n`; `([\s\S]*?)` extrae 321 chars |
| **BOM desplaza la línea del error** | ❌ **Falso** | Con BOM → `:4`; sin BOM → `:4`. Idéntico |
| **`-Encoding ASCII` es mejor** | ❌ **Falso** | 10 caracteres → `?`. Corrupción silenciosa (`exit=0`) |
| `node --check` no cubre `no-undef` | ✅ Correcto | `totalNoDefinido` → `exit=0` |
| **`npm install` no completa** | ❌ **Falso** | 78 paquetes, 38 s, `exit=0`, ESLint v10.16.0 ejecuta |
| ESLint no es viable | ❌ **Falso** | Viable sin `npm run`: `node node_modules\eslint\bin\eslint.js .` |
| Capa 1 primero | ✅ De acuerdo | `app.js` 19.390 líneas vs 1.815 chars inline |

---

## Las tres capas reales

| Capa | Herramienta | Estado aquí | Qué detecta |
|---|---|---|---|
| Sintaxis | `node --check` | ✅ Sin instalar nada | redeclaraciones, llaves, template literals |
| Semántica | ESLint `no-undef` / `no-unused-vars` | ✅ Instala en 38 s | variables fantasma, código muerto |
| Formato | Prettier | ✅ | estilo |

**No son alternativas. Son capas distintas.** `node --check` no sustituye a ESLint.

---

## Lo que funciona y lo que no

| Comando | Resultado | Motivo |
|---|---|---|
| `node --check archivo.js` | ✅ | Nativo de Node |
| `node node_modules\eslint\bin\eslint.js .` | ✅ | Entry point JS directo |
| `npm install eslint` | ✅ 78 paquetes / 38 s | Node ejecuta `npm-cli.js` |
| `.\node_modules\.bin\eslint.ps1` | ✅ | Delega a `node.exe` |
| `npm run lint` | ❌ | npm usa `cmd.exe` → `eslint.cmd` → GPO |
| `.\node_modules\.bin\eslint.cmd` | ❌ | `.cmd` bloqueado en todas las rutas |
| `biome.exe` | ❌ | 106 MB fuera de `%TEMP%` → GPO |

**Conclusión:** los `scripts` de `package.json` no sirven aquí. Hay que invocar
los entry points JS directamente.

---

## Trampas de implementación (verificadas)

### 1. Codificación: usar `-Encoding UTF8`, nunca ASCII

```
Original : configuración, sección, niño, araña, español
ASCII    : configuraci??n, secci??n, ni??o, ara??a, espa??ol   <- 10 '?'
UTF8     : configuración, sección, niño, araña, español        <- correcto
```

`node --check` da `exit=0` en **ambos**. La corrupción es invisible al validador.

Alternativas probadas:

| Método | Bytes iniciales | Acentos | Veredicto |
|---|---|---|---|
| `Set-Content -Encoding UTF8` | `239,187,191` (BOM) | ✅ conserva | **usar esta** |
| `[IO.File]::WriteAllText` sin BOM | — | — | ❌ bloqueado (`Cannot create type`) |
| `Set-Content -Encoding Default` | `47,47,32` | ⚠️ ANSI | depende del sistema |
| `Out-File -Encoding utf8` | `239,187,191` | ✅ | equivalente |

El BOM **no** desplaza la línea del error. No hay motivo para evitarlo.

### 2. `2>$null` mata el diagnóstico

```
2>$null  exit=1  líneas=0     <- limpio, pero SIN mensaje
2>&1     exit=1  líneas=9     <- con SyntaxError + RemoteException
```

Usar `2>&1` y filtrar el wrapper del host:

```powershell
$salida = & $nodeExe --check $ruta 2>&1
if ($LASTEXITCODE -ne 0) {
    $salida | Where-Object {
        [string]$_ -match "SyntaxError|Error:" -and [string]$_ -notlike "*RemoteException*"
    } | Select-Object -First 1
}
```

### 3. Regex de extracción: `[\s\S]`, no `.`

```powershell
$patron = '<script[^>]*>([\s\S]*?)</script>'
$bloques = [regex]::Matches($texto, $patron)
```

`.aspx` no se puede pasar directo: `ERR_UNKNOWN_FILE_EXTENSION`. Hay que extraer
el bloque a un `.js` temporal (en `%TEMP%`) y validar ese.

---

## `tools\check-js.ps1` — implementado y validado

### Uso

```powershell
.\tools\check-js.ps1                        # js\*.js del proyecto
.\tools\check-js.ps1 -IncluirAspx           # + bloques <script> de .aspx
.\tools\check-js.ps1 -Ruta C:\proy -Detallado
```

### Códigos de salida

| Exit | Significado |
|---|---|
| `0` | Todo válido |
| `1` | Errores de sintaxis |
| `2` | No hay node, o la ruta no existe |

### Resultados de la prueba

**Con el bug real:**

```
  CAPA 1 - archivos .js
    XX  roto.js
          SyntaxError: Identifier 'longitudRecorrido' has already been declared
    OK  app.js (sin errores)

  CAPA 2 - JS inline en .aspx / .html
    XX  ConBug.aspx  (bloque <script> #1)
          SyntaxError: Identifier 'longitudRecorrido' has already been declared

 HAY 2 ERROR(ES) DE SINTAXIS en 4 archivo(s)     ->  exit 1
```

**Proyecto limpio:**

```
    OK  1 archivo(s) sin errores de sintaxis
    OK  1 pagina(s) sin errores en el JS inline

 VALIDO - 2 archivo(s) revisado(s), 0 errores     ->  exit 0
```

**Acentos conservados:** `.aspx` con `Configuración`, `Sección`, `niño`, `araña`,
`año` → pasa sin corromperse.

---

## Lo que `check-js.ps1` NO detecta

```
  NOTA: esto solo valida SINTAXIS.
  No detecta variables no definidas ni no usadas (eso es ESLint).
```

Verificado: `totalNoDefinido` y `nuncaUsada` → `exit=0`. Ese hueco solo lo cubre
ESLint, que **sí instala** (`npm install eslint` → 78 paquetes, 38 s).

---

## Prioridad de implementación

| Orden | Acción | Cobertura | Estado |
|---|---|---|---|
| 1 | `node --check` sobre `js/*.js` | 19.390 líneas de `app.js` | ✅ listo |
| 2 | Extracción `<script>` de `.aspx` | 1.815 chars (8,5%) | ✅ listo, opcional |
| 3 | ESLint (`no-undef`, `no-unused-vars`) | semántica | ⚠️ requiere `package.json` |
| 4 | Prettier | formato | ⚠️ requiere `package.json` |

**El bug de producción** (`let` + `const` duplicado) lo atrapa el paso 1.
`node --check` lo detecta en `js/*.js` y en los bloques inline.
