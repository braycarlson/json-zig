import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { argv, env, exit } from 'node:process';
import { WASI } from 'node:wasi';

function programRun(module, args) {
    assert(module instanceof WebAssembly.Module);
    assert(args.length > 0);

    const wasi = new WASI({
        args,
        env,
        preopens: { '.': '.' },
        returnOnExit: true,
        version: 'preview1',
    });

    const instance = new WebAssembly.Instance(module, wasi.getImportObject());
    const exitCode = wasi.start(instance);

    assert(Number.isInteger(exitCode));

    return exitCode;
}

const module = await WebAssembly.compile(await readFile(argv[2]));

exit(programRun(module, argv.slice(2)));
