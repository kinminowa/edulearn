module.exports = function ownedRuntime(process) {
  return /^javaw?\.exe$/i.test(process?.Name ?? '') &&
    /cloud-firestore-emulator[^\r\n]*\s--project_id(?:=|\s+)demo-edulearn(?:\s|$)/.test(process?.CommandLine ?? '');
};
