# Uso de IA

El análisis se hizo con **Claude** (Anthropic), en Claude Code, como asistente. El autor autenticaba en el servidor y decidía qué analizar. La IA escribía consultas SQL y scripts de Python y MATLAB, y explicaba lo que encontraba. **La IA nunca recibió la contraseña para escribirla:** el autor entró al servidor y creó el archivo de credenciales en el propio servidor.

## Qué aportó la IA

- **Reconocimiento de la base**: consultas para entender las dos tablas, su tamaño, sus rangos y cómo se relacionan. Por ejemplo, que `CA01` en `ciclos` es `CA-01` en `telemetria`.
- **Extracción completa** de los datos, verificada contra la base: los conteos y rangos de fechas por camión coinciden exactamente.
- **Diccionario de datos** e **inventario de irregularidades**: 29 problemas, con su gravedad y qué hacer con cada uno.
- **Las cifras del hallazgo** y la idea de comprobar `toneladas_reales` con física: gasto de combustible y velocidad en subida, cargado frente a vacío.
- **La separación de la fase de carguío** en cola, maniobra y carga a partir de la telemetría, y la medición del combustible gastado con el camión detenido.
- **Las figuras en MATLAB y Python**, el **reporte HTML**, la **consulta SQL diaria** y la **presentación en LaTeX**.

## Qué se corrigió o cambió

| Lo que propuso la IA | Qué estaba mal | Qué se hizo |
|---|---|---|
| Elegir el "mejor" y el "peor" recorrido de cada camión por tiempo, frente a una ruta "normal" | Suponía una ruta normal que los datos no justifican, y el tiempo no dice si un viaje fue malo | El autor pidió que el peor fuera el de **menos datos** y **más combustible**, y que las rutas salieran de los datos. Finalmente se descartó la idea de mejor y peor |
| Figuras con todos los ciclos de una ruta superpuestos | Ilegibles: cientos de líneas encimadas | El autor pidió **una figura por ruta**, organizada por camión, con el detalle de un ciclo y el peso |
| Elegir el ciclo "típico" de cada ruta solo por su consumo | Salió un ciclo con 15 minutos de cola en el carguío, que no representaba la ruta | Ahora se elige por consumo **y** duración cercanos a la mediana |
| Unir con líneas los puntos de telemetría | Ocultaba los huecos: parecía que había datos donde no llegaron | El autor pidió que donde no llegan datos la línea quede **en blanco** |
| "CA04 es el camión que menos consume" | Su caudal marca 0 incluso andando: es un sensor dañado | Se excluyó CA04 de toda comparación de combustible |
| "Consumo fantasma" en el contador de combustible | Eran huecos de transmisión: el contador siguió sumando sin transmitir | Se pasó a "qué se descartó" |
| "Las rutas con la excavadora EX04 gastan 4 veces más" | Son rutas más largas: sin normalizar por distancia no es desperdicio | Se dejó como dato para revisar, no como hallazgo |
| Estimar la cola en carguío solo con los ciclos de los 6 camiones de la base | Salía casi nula (0,4 min): esos camiones rara vez coinciden en la misma pala, y la cola la forman camiones que no están en los datos | Se midió con la telemetría: el último tramo inmóvil antes de salir cargado es la carga y lo anterior, cola. Resultado: 3,3 min de cola por ciclo. El autor fue quien pidió revisar las colas |

**La idea inicial del autor, y cómo cambió.** El autor pensaba proponer una báscula o un sensor de vibración para medir la carga, bajo el supuesto de que la carga no se medía. Al revisar los datos con la IA se vio que la medición **ya existe** (`toneladas_reales`) y que el problema es que el despacho no la usa. Eso cambió el hallazgo: no hace falta instalar nada, hace falta usar lo que ya se mide. Por eso el autor exigió una prueba física antes de afirmarlo.

**También se corrigieron problemas técnicos:** figuras de MATLAB que se exportaban en blanco con demasiados puntos, fechas con y sin milisegundos, textos con caracteres que MATLAB no mostraba, y diapositivas que se desbordaban al compilar la presentación.

## Cómo se verificó lo que aportó la IA

- **Las cifras del README** salen de un solo script ([`scripts/resumen_hallazgo.py`](scripts/resumen_hallazgo.py)), no de lo que dijo la IA en el chat.
- **La extracción** se comparó con conteos hechos directamente en la base.
- **El hallazgo principal** se sometió a una prueba con un control (el retorno vacío) que podía haberlo refutado.
- **Las figuras** se revisaron una por una cuando eran pocas, y por muestreo cuando eran cientos, buscando además las que salieran en blanco.
