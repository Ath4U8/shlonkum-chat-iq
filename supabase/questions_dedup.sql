-- تنظيف الأسئلة المكررة بنص السؤال والفئة (يحذف النسخة الأحدث ويبقي الأقدم)
-- شغّله مرة واحدة بعد تنفيذ الدفعات 1 و2 و3 و4
delete from iq_questions q
using iq_questions q2
where q.question = q2.question
  and q.category = q2.category
  and q.id > q2.id;
