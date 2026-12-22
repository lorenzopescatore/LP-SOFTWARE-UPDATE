const fs = require('node:fs');
const crypto = require('node:crypto');
const path = require('node:path');
const assert = require('node:assert/strict');

const publicKey = '-----BEGIN PUBLIC KEY-----\nMCowBQYDK2VwAyEAGJ/aQcnrgEkdMNDY0I9MwcDKfls5HKUmDjzcJntw6/c=\n-----END PUBLIC KEY-----';
const manifest = JSON.parse(fs.readFileSync('pec-v4/stable.json', 'utf8'));
const expectedURL = 'https://github.com/lorenzopescatore/LP-SOFTWARE-UPDATE/releases/download/lp-pec-facile-v4/LP_PEC_FACILE.exe';
const exe = 'LP_PEC_FACILE.exe';
const data = [manifest.app,manifest.version,manifest.url,manifest.sha256,manifest.size,manifest.notes,''].join('\n');
assert.equal(manifest.app,'lp-pec-facile');
assert.equal(manifest.version,'4');
assert.equal(manifest.url,expectedURL);
assert.ok(crypto.verify(null,Buffer.from(data),publicKey,Buffer.from(manifest.signature,'base64')));
assert.equal(manifest.sha256,process.env.EXE_SHA);
if (!process.argv[2]) {
  const dir = 'pec-v4/parts';
  const names = fs.readdirSync(dir).sort();
  const fd = fs.openSync(exe,'wx');
  names.forEach((name,index) => {
    assert.equal(name,'part-'+String(index).padStart(4,'0'));
    fs.writeFileSync(fd,fs.readFileSync(path.join(dir,name)));
  });
  fs.closeSync(fd);
}
const result = fs.readFileSync(process.argv[2] || exe);
assert.equal(result.length,manifest.size);
assert.equal(result.subarray(0,2).toString(),'MZ');
assert.equal(crypto.createHash('sha256').update(result).digest('hex'),manifest.sha256);
console.log('Versione 4 verificata con Ed25519 e SHA-256',manifest.sha256,manifest.size);
