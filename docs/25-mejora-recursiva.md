# 25 · Mejora recursiva de Intelligence Code

Intelligence Code propone un cambio de su propio código, se mide con encargos que no ha
visto y **una persona decide**. Nada se aplica, se sube ni se publica solo.

```sh
python3 tool/banco_real.py --bajar                          # una vez, con conexión
python3 tool/mejora.py proponer ~/mejora modelo.gguf        # propone y mide
python3 tool/mejora.py medir ~/mejora cambio.patch a.gguf b.gguf   # mide uno tuyo
```

El resultado queda en `~/mejora/informe.md`: qué mejora, qué empeora, falsos, tiempo y
qué probabilidad hay de que sea casualidad. Si te convence, el informe trae la orden para
aplicarlo.

## Qué tiene que superar un cambio

1. **Tocar solo cómo trabaja el agente** (`PERMITIDO` en `tool/mejora.py`). Las pruebas, el
   banco, el aislamiento, los archivos protegidos y el filtro de secretos los revisa una
   persona: el banco no notaría que han empeorado.
2. **El análisis y las pruebas del agente.**
3. **Los encargos de ajuste** (`tool/banco_code.py`): tiene que ganar más de los que pierde.
4. **Los encargos de examen** (`tool/banco_real.py`, fallos reales de bibliotecas): no puede
   perder. El agente que propone nunca los ve; tampoco las pruebas reservadas.

En los dos: ningún falso «verificado» más y como mucho un 25 % más de tiempo. Pasar de
«correcto, con duda» a «verificado» cuenta como mejora.

## Límites

- **Un modelo pequeño casi nunca sabrá mejorar el agente.** Varias ideas razonables, escritas
  por personas y por modelos grandes, empeoraron los modelos pequeños. Por eso lo que decide
  es la medida.
- Con temperatura 0 repetir da lo mismo: para tener más datos, mide con más modelos.
- Si «por azar» pasa de 0,05, el resultado no demuestra nada.
- Cada uso del examen lo gasta un poco, porque se acaba eligiendo lo que le va bien.
  `historial.jsonl` lleva la cuenta; de vez en cuando hay que añadir encargos nuevos.
- Requiere Linux con Flutter y Bubblewrap. Una medida completa con un modelo de 4B en un
  equipo sin GPU dura horas.

Pruebas del propio juez: `python3 -m unittest discover -s tool -p '*_test.py'`.
