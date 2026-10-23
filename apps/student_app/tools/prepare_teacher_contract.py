"""Generate the authoritative combined rules from reviewed portal + student sources."""
import json
import os
from pathlib import Path

def write_atomic(path, content):
    temporary = path.with_suffix(path.suffix + '.tmp')
    temporary.write_text(content, encoding='utf-8')
    os.replace(temporary, path)

app = Path(__file__).resolve().parents[1]
teacher = app.parents[1] / 'work' / 'teacher-integration-review'
student_source = app / 'firebase/student-access.source.rules'
portal_source = app / 'firebase/teacher-portal.source.rules'
if not student_source.exists():
    student_source.write_text((app / 'firebase/enrollment.firestore.rules').read_text(), encoding='utf-8')
if not portal_source.exists():
    portal_source.write_text((teacher / 'firebase/firestore.rules').read_text(), encoding='utf-8')

student = student_source.read_text(encoding='utf-8')
student = student.replace("return c.active == true && t.active == true", "return c.get('active', c.get('status', '') == 'active') == true && c.get('status', 'active') != 'archived' && t.active == true")
student_source.write_text(student, encoding='utf-8')
body = student.split('match /databases/{database}/documents {', 1)[1].rsplit('  }', 1)[0]
body = body.replace('    function signedIn() { return request.auth != null; }', '')
portal = portal_source.read_text(encoding='utf-8')
portal = portal.replace("function isMine(data) { return signedIn() && data.teacherId == uid(); }", "function approvedTeacher() { return signedIn() && get(/databases/$(database)/documents/users/$(request.auth.uid)).data.role == 'teacher' && get(/databases/$(database)/documents/users/$(request.auth.uid)).data.active == true; }\n    function isMine(data) { return approvedTeacher() && data.teacherId == uid(); }")
portal = portal.replace('return classId is string &&', 'return approvedTeacher() && classId is string &&').replace('return studentId is string &&', 'return approvedTeacher() && studentId is string &&')
portal = portal.replace("allow create: if signedIn() && uid() == teacherId\n        && request.resource.data.role == 'teacher';", "allow create: if false; // approved profiles are provisioned by trusted server tools")
end = portal.rfind('  }')
combined = '// GENERATED: tools/prepare_teacher_contract.py. Deploy only from the student backend repository.\n' + portal[:end] + body + '\n' + portal[end:]
write_atomic(app / 'firebase/enrollment.firestore.rules', combined)
write_atomic(teacher / 'firebase/firestore.rules', combined)
storage = (teacher / 'firebase/storage.rules').read_text(encoding='utf-8')
storage = storage.replace('return request.auth != null && request.auth.uid == uid;', "return request.auth != null && request.auth.uid == uid && firestore.get(/databases/(default)/documents/users/$(uid)).data.role == 'teacher' && firestore.get(/databases/(default)/documents/users/$(uid)).data.active == true;")
storage = storage.replace('allow read: if request.auth != null;', 'allow read: if isOwner(uid);')
write_atomic(app / 'firebase/storage.rules', storage)
write_atomic(teacher / 'firebase/storage.rules', storage)
indexes = json.loads((teacher / 'firebase/firestore.indexes.json').read_text())
(app / 'firebase/firestore.indexes.json').write_text(json.dumps(indexes, indent=2), encoding='utf-8')
print('Combined rules and teacher indexes prepared; nothing deployed.')
