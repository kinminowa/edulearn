export function releaseTag(version) {
  if(typeof version!=='string'||!/^\d+\.\d+\.\d+\+\d+$/.test(version)) {
    throw new Error('Release manifest must contain a semantic version and numeric build.');
  }
  return 'classroom-pilot-v'+version.replace('+','-');
}
