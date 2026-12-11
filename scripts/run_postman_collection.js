#!/usr/bin/env node
'use strict';

/**
 * Execute this repository's collection and its actual pm.test scripts on Node 20+.
 * This is a small local compatibility runner, NOT Postman Runtime or Newman.
 * Supported script APIs are deliberately limited to those used in this collection:
 * variables, collectionVariables, response, expect(...).to.eql(...), test,
 * sendRequest(callback), setTimeout and clearTimeout.
 *
 * Usage:
 *   node scripts/run_postman_collection.js --check
 *   node scripts/run_postman_collection.js --env docs/postman_environment.json
 *   node scripts/run_postman_collection.js --folder "04" --set order_url=http://127.0.0.1:8002
 *   node scripts/run_postman_collection.js --out .runtime/postman-results.json
 *
 * Run only on test databases. The collection creates a test customer, temporarily
 * changes/restores a profile, cancels test orders and leaves one COMPLETED order.
 * No inventory reset or database deletion is performed by this runner.
 */
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const ROOT = path.resolve(__dirname, '..');

function options(argv) {
  const result = { collection: path.join(ROOT, 'docs/postman_collection.json'), set: [] };
  for (let index = 0; index < argv.length; index += 1) {
    const flag = argv[index];
    if (flag === '--check') result.check = true;
    else if (['--collection', '--env', '--folder', '--out', '--set'].includes(flag)) {
      if (!argv[index + 1]) throw new Error(`Missing value after ${flag}`);
      const value = argv[++index];
      if (flag === '--set') result.set.push(value);
      else result[flag.slice(2)] = value;
    } else throw new Error(`Unknown argument: ${flag}`);
  }
  return result;
}

function scriptSources(item, kind) {
  return (item.event || []).filter(event => event.listen === kind).map(event =>
    Array.isArray(event.script.exec) ? event.script.exec.join('\n') : event.script.exec);
}

function leafRequests(items, parents = []) {
  return items.flatMap(item => item.item
    ? leafRequests(item.item, [...parents, item])
    : [{ item, parents }]);
}

function responseObject(response, text) {
  return {
    code: response.status,
    json: () => JSON.parse(text),
    text: () => text,
    headers: { get: name => response.headers.get(name) },
    to: { have: { status: value => assert.equal(response.status, value) } },
  };
}

async function run(argv) {
  const config = options(argv);
  const collection = JSON.parse(fs.readFileSync(config.collection, 'utf8'));
  const env = new Map();
  if (config.env) {
    const environment = JSON.parse(fs.readFileSync(config.env, 'utf8'));
    for (const entry of environment.values || []) {
      if (entry.enabled !== false) env.set(entry.key, entry.value);
    }
  }
  for (const override of config.set) {
    const separator = override.indexOf('=');
    if (separator < 1) throw new Error('--set expects key=value');
    env.set(override.slice(0, separator), override.slice(separator + 1));
  }
  const variables = new Map((collection.variable || []).map(entry => [entry.key, entry.value]));
  const local = new Map();
  const lookup = key => local.has(key) ? local.get(key) : env.has(key) ? env.get(key) : variables.get(key);
  const replace = source => String(source).replace(/\{\{([^{}]+)\}\}/g, (_, key) => {
    if (key === '$guid' || key === '$randomUUID') return crypto.randomUUID();
    const value = lookup(key);
    if (value === undefined) throw new Error(`Unresolved variable: ${key}`);
    return String(value);
  });
  let leaves = leafRequests(collection.item || [], [collection]);
  if (config.folder) {
    const folders = (collection.item || []).filter(item => item.item && item.name.startsWith(config.folder));
    if (folders.length !== 1) throw new Error('The --folder prefix must identify exactly one folder.');
    leaves = leafRequests(folders, [collection]);
  }
  if (!leaves.length) throw new Error('No requests selected.');
  for (const { item, parents } of leaves) {
    if (!item.request || !item.request.method || !item.request.url) throw new Error('Malformed request: ' + item.name);
    for (const ancestor of [...parents, item]) {
      for (const kind of ['prerequest', 'test']) {
        for (const source of scriptSources(ancestor, kind)) new vm.Script(source, { filename: item.name + ':' + kind });
      }
    }
  }
  if (config.check) {
    console.log(JSON.stringify({ collection: collection.info.name, requests: leaves.length, scripts: 'syntax valid', runtime: 'custom Node compatibility runner; no HTTP executed' }, null, 2));
    return { failures: 0 };
  }

  const report = {
    collection: collection.info.name,
    runtime: 'Custom Node compatibility runner (not Postman Runtime/Newman)',
    started_at: new Date().toISOString(),
    requests: [],
    failures: 0,
  };
  async function send(specification) {
    const url = replace(typeof specification.url === 'string' ? specification.url : specification.url.raw);
    const parsed = new URL(url);
    if (!['http:', 'https:'].includes(parsed.protocol)) throw new Error('HTTP(S) URLs are required.');
    const headers = {};
    const entries = specification.header || [];
    if (Array.isArray(entries)) {
      for (const entry of entries) if (!entry.disabled) headers[entry.key] = replace(entry.value);
    } else {
      for (const [key, value] of Object.entries(entries)) headers[key] = replace(value);
    }
    let body;
    if (specification.body) {
      if (specification.body.mode !== 'raw') throw new Error('Only raw request bodies are supported.');
      body = replace(specification.body.raw);
    }
    const response = await fetch(url, { method: specification.method || 'GET', headers, body, signal: AbortSignal.timeout(25000) });
    return responseObject(response, await response.text());
  }

  async function execute(source, itemResult, response) {
    let pending = 0;
    const timers = new Set();
    const recordError = error => itemResult.assertions.push({ name: 'Script execution', passed: false, message: error.message });
    const trackedSetTimeout = (callback, delay = 0) => {
      pending += 1;
      const timer = setTimeout(() => {
        timers.delete(timer);
        try { callback(); } catch (error) { recordError(error); }
        finally { pending -= 1; }
      }, delay);
      timers.add(timer);
      return timer;
    };
    const trackedClearTimeout = timer => {
      if (timers.delete(timer)) { clearTimeout(timer); pending -= 1; }
    };
    const pm = {
      variables: { get: lookup, set: (key, value) => local.set(key, value), replaceIn: replace },
      collectionVariables: { get: key => variables.get(key), set: (key, value) => variables.set(key, value), unset: key => variables.delete(key) },
      environment: { get: key => env.get(key), set: (key, value) => env.set(key, value) },
      response,
      expect(value) {
        return { to: { eql(expected) {
          // JSON-normalize objects crossing vm contexts before comparing prototypes.
          const clone = object => object !== undefined && typeof object === 'object' ? JSON.parse(JSON.stringify(object)) : object;
          assert.deepEqual(clone(value), clone(expected));
        } } };
      },
      test(name, callback) {
        try { callback(); itemResult.assertions.push({ name, passed: true }); }
        catch (error) { itemResult.assertions.push({ name, passed: false, message: error.message }); }
      },
      sendRequest(specification, callback) {
        pending += 1;
        send(specification).then(
          result => { try { callback(null, result); } catch (error) { recordError(error); } },
          error => { try { callback(error, null); } catch (other) { recordError(other); } },
        ).finally(() => { pending -= 1; });
      },
    };
    const context = vm.createContext({ pm, setTimeout: trackedSetTimeout, clearTimeout: trackedClearTimeout, console: { log() {}, warn() {}, error() {} } });
    new vm.Script(source).runInContext(context, { timeout: 1500 });
    const deadline = Date.now() + 30000;
    while (pending > 0 && Date.now() < deadline) await new Promise(resolve => setTimeout(resolve, 20));
    if (pending > 0) {
      for (const timer of timers) clearTimeout(timer);
      throw new Error('Collection script exceeded the 30 second asynchronous limit.');
    }
  }

  for (const { item, parents } of leaves) {
    const started = Date.now();
    const itemResult = { name: item.name, folder: parents.at(-1).name, assertions: [] };
    try {
      for (const ancestor of [...parents, item]) {
        for (const source of scriptSources(ancestor, 'prerequest')) await execute(source, itemResult);
      }
      const response = await send(item.request);
      itemResult.http_status = response.code;
      for (const ancestor of [...parents, item]) {
        for (const source of scriptSources(ancestor, 'test')) await execute(source, itemResult, response);
      }
    } catch (error) {
      itemResult.assertions.push({ name: 'Request/script execution', passed: false, message: error.message });
    }
    itemResult.elapsed_ms = Date.now() - started;
    itemResult.passed = itemResult.assertions.length > 0 && itemResult.assertions.every(assertion => assertion.passed);
    report.requests.push(itemResult);
    console.log(`${itemResult.passed ? 'PASS' : 'FAIL'} ${item.name} (${itemResult.http_status || 'no response'})`);
    if (!itemResult.passed) {
      report.failures += 1;
      break; // Keep dependent steps from running against an invalid setup.
    }
  }
  report.finished_at = new Date().toISOString();
  report.selected_requests = leaves.length;
  report.completed_requests = report.requests.length;
  report.assertions = report.requests.reduce((count, item) => count + item.assertions.length, 0);
  report.passed_assertions = report.requests.reduce((count, item) => count + item.assertions.filter(assertion => assertion.passed).length, 0);
  if (config.out) {
    fs.mkdirSync(path.dirname(path.resolve(config.out)), { recursive: true });
    fs.writeFileSync(config.out, JSON.stringify(report, null, 2) + '\n', 'utf8');
  }
  console.log(JSON.stringify({ completed_requests: report.completed_requests, selected_requests: report.selected_requests, assertions: report.assertions, passed_assertions: report.passed_assertions, failures: report.failures, runtime: report.runtime }, null, 2));
  return report;
}

if (require.main === module) {
  run(process.argv.slice(2)).then(result => { process.exitCode = result.failures ? 1 : 0; }).catch(error => {
    console.error(error.message);
    process.exitCode = 1;
  });
}

module.exports = { run };
