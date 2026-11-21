import 'package:edulearn_core/edulearn_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main(){
  test('Supabase staff records preserve disabled status and official display names',(){
    final teacher=teacherFromSupabase({'user_id':'teacher','display_name':'Official Teacher','active':false});
    expect(teacher.uid,'teacher');expect(teacher.isDisabled,true);expect(teacher.displayName,'Official Teacher');
  });
  test('Supabase class and roster records preserve IDs, grade, code and official name',(){
    final cls=classFromSupabase({'id':'class','teacher_id':'teacher','grade_level':6,'section':'Rizal',
      'subject':'AP','class_code':'RIZAL-6A','student_count':1,'status':'archived'});
    expect(cls.classCode,'RIZAL-6A');expect(cls.studentCount,1);expect(cls.isArchived,true);
    final student=studentFromSupabase({'id':'student','name':'Official Learner','student_number':'S-001',
      'class_id':'class','classes':{'grade_level':6}});
    expect(student.gradeLevel,6);expect(student.name,'Official Learner');expect(student.classId,cls.id);
  });
  test('admin profile keeps its photo so the header and sidebar can show it',(){
    final admin=adminFromSupabase({'user_id':'a1','display_name':'Rosa Dizon','email':'r@school.ph','photo_path':'a1/photo-2.jpg'});
    expect(admin.photoPath,'a1/photo-2.jpg');expect(admin.initials,'RD');
    expect(adminFromSupabase({'user_id':'a2','display_name':'Ben Cruz'}).photoPath,isNull);
  });
}
