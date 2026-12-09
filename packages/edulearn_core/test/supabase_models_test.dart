import 'package:edulearn_core/edulearn_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main(){
  classworkStandingTests();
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
  test('admin attendance counts only teacher-confirmed records; quest marks stay pending',(){
    final s=studentFromSupabase({'id':'s1','name':'Ana','class_id':'c1','student_number':'0001','attendance':[
      {'status':'present','confirmed':true,'day':'2026-11-17'},{'status':'late','confirmed':true,'day':'2026-11-18'},
      {'status':'absent','confirmed':true,'day':'2026-11-19'},{'status':'present','confirmed':false,'day':'2026-11-20'}]});
    expect(s.attendanceRate,closeTo(2/3,1e-9));expect(s.absences,1);expect(s.lateCount,1);expect(s.pendingAttendance,1);
    final none=studentFromSupabase({'id':'s2','name':'Ben','class_id':'c1','student_number':'0002',
      'attendance':[{'status':'present','confirmed':false,'day':'2026-11-20'}]});
    expect(none.attendanceRate,isNull,reason:'nothing final yet');expect(none.pendingAttendance,1);
  });
}

void classworkStandingTests(){
  // Two published quizzes for the class, one assigned only to another learner, one draft.
  final work=[
    {'id':'w1','status':'published','config':{}},
    {'id':'w2','status':'closed','config':{'assignedStudentIds':<String>[]}},
    {'id':'w3','status':'published','config':{'assignedStudentIds':['someone-else']}},
    {'id':'w4','status':'draft','config':{}},
  ];
  test('admin roster shows the same classwork average and missing count as the teacher portal',(){
    final student=studentFromSupabase({'id':'s1','name':'Ana','class_id':'c1','student_number':'001',
      'classes':{'grade_level':4,'classwork':work},
      'submissions':[{'work_id':'w1','score':8,'max_score':10}]});
    expect(student.averageScore,closeTo(0.8,1e-9));
    expect(student.missingCount,1,reason:'w2 is still due; w3 is not theirs; w4 is a draft');
    final none=studentFromSupabase({'id':'s2','name':'Ben','class_id':'c1','student_number':'002',
      'classes':{'grade_level':4,'classwork':work},'submissions':[{'work_id':'w1','score':null,'max_score':10}]});
    expect(none.averageScore,isNull,reason:'a pending submission has no score yet');
    expect(none.missingCount,1);
  });
  test('admin class completion and average come from live classwork and submissions',(){
    final cls=classFromSupabase({'id':'c1','teacher_id':'t','grade_level':4,'section':'A','subject':'AP',
      'class_code':'A-4','student_count':2,'status':'active','classwork':work,'roster':[
        {'id':'s1','active':true,'submissions':[{'work_id':'w1','score':8,'max_score':10},{'work_id':'w2','score':6,'max_score':10}]},
        {'id':'s2','active':true,'submissions':[{'work_id':'w1','score':10,'max_score':10}]},
        {'id':'gone','active':false,'submissions':<Map>[]},
      ]});
    expect(cls.completionRate,closeTo(3/4,1e-9));
    expect(cls.averageScore,closeTo((0.7+1.0)/2,1e-9));
    final empty=classFromSupabase({'id':'c2','teacher_id':'t','grade_level':4,'section':'B','subject':'AP',
      'class_code':'B-4','status':'active'});
    expect(empty.completionRate,0);expect(empty.averageScore,0);
  });
}
