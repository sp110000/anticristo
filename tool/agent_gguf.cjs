const readline = require('node:readline');
(async () => {
  const {getLlama, LlamaLogLevel} = await import('node-llama-cpp');
  const llama = await getLlama({gpu:false, logLevel:LlamaLogLevel.error, build:'never'});
  const model = await llama.loadModel({modelPath:process.argv[2]});
  const context = await model.createContext({contextSize:4096});
  const seq = context.getSequence();
  try {
    for await (const line of readline.createInterface({input:process.stdin})) {
      await seq.clearHistory();
      const request = JSON.parse(line);
      const limit = request.limit ?? 180;
      const ids = model.tokenize(request.prompt ?? request, true);
      const output = [];
      for await (const id of seq.evaluate(ids,{temperature:0})) {
        if (model.isEogToken(id)) break;
        output.push(id);
        if (output.length >= limit) break;
      }
      console.log(JSON.stringify(model.detokenize(output)));
    }
  } finally { await llama.dispose(); }
})().catch(e => { console.error(e); process.exit(1); });
