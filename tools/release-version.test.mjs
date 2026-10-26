import test from 'node:test';
import assert from 'node:assert/strict';
import {releaseTag} from './release-version.mjs';
test('published manifest versions resolve their own immutable release tag',()=>{
  for(const version of ['0.1.0+2','0.1.0+4','0.1.0+15','1.2.3+104']) {
    assert.equal(releaseTag(version),'classroom-pilot-v'+version.replace('+','-'));
  }
});
test('malformed versions cannot alter the GitHub request path',()=>{
  for(const version of [undefined,null,4,'0.1.0','0.1.0+four','../releases','0.1.0+4/other']) {
    assert.throws(()=>releaseTag(version),/Release manifest/);
  }
});
