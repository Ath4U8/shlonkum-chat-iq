# -*- coding: utf-8 -*-
# وثيقة شلونكم چات IQ — مولّد PDF v2 (جداول حقيقية + فهرس + علامات مرجعية + رسوم)
import datetime
from fpdf import FPDF, TextStyle
from fpdf.fonts import FontFace
from fpdf.enums import TableBordersLayout

OUT = '/workspace/pdf_work/shlonkum_technical_doc.pdf'
REG = '/tmp/Amiri-Regular.ttf'
BOLD = '/tmp/Amiri-Bold.ttf'
MONO = '/tmp/JetBrainsMono.ttf'

GOLD  = (146, 110, 40)
GOLD2 = (90, 66, 20)
DARK  = (40, 40, 40)
GRAY  = (110, 110, 110)
CODE_BG = (243, 243, 240)
HDR_BG  = (146, 110, 40)
ROW_ALT = (249, 246, 238)
BOX_BG  = (240, 244, 250)
DOC_TITLE = 'وثيقة شلونكم چات IQ التقنية الداخلية'
DOC_VER = 'المراجعة 2 — 20 كانون الأول (ديسمبر) 2026'

class Doc(FPDF):
    def header(self):
        if self.page_no() <= 2:
            return
        self.set_font('Amiri', '', 8.5)
        self.set_text_color(*GRAY)
        self.set_text_shaping(True)
        self.set_y(7)
        self.set_x(self.l_margin)
        self.cell(self.epw, 5, 'شلونكم چات IQ — وثيقة تقنية داخلية · سرية', align='R')
        self.set_y(14)
    def footer(self):
        if self.page_no() <= 1:
            return
        self.set_y(-14)
        self.set_font('Amiri', '', 9)
        self.set_text_color(*GRAY)
        self.set_text_shaping(True)
        self.set_x(self.l_margin)
        self.cell(self.epw, 7, f'— {self.page_no()} —', align='C')
        self.set_x(self.l_margin)
        self.set_font('Amiri', '', 8)
        self.cell(60, 7, 'سرية داخلية', align='R')
        self.set_text_color(*DARK)

pdf = Doc('P', 'mm', 'A4')
pdf.set_margins(16, 17, 16)
pdf.set_auto_page_break(True, margin=19)
pdf.add_font('Amiri', '', REG)
pdf.add_font('Amiri', 'B', BOLD)
pdf.add_font('Mono', '', MONO)
pdf.set_text_shaping(True)
pdf.set_title('شلونكم چات IQ — الوثيقة التقنية الداخلية')
pdf.set_author('Atheer Sami — فريق شلونكم چات IQ')
pdf.set_subject('توثيق تقني داخلي: البنية، الشبكة، الإشعارات، المكالمات، الألعاب، البناء والنشر')
pdf.set_keywords('شلونكم, شلونكم چات, Supabase, WebRTC, FCM, Flutter, توثيق تقني')
pdf.set_lang('ar')
pdf.set_creator('gen_doc2.py (fpdf2 2.9.0)')
pdf.set_section_title_styles(
    level0=TextStyle(font_family='Amiri', font_size_pt=15.5, font_style='B', color=GOLD),
    level1=TextStyle(font_family='Amiri', font_size_pt=12, font_style='B', color=GOLD2),
)

EPW = 178.0

def _ensure(space):
    if pdf.get_y() + space > pdf.page_break_trigger:
        pdf.add_page()

def h1(t, toc=True):
    _ensure(34)
    pdf.ln(2)
    if toc:
        pdf.start_section(t, 0)
    else:
        pdf.set_font('Amiri', 'B', 15.5); pdf.set_text_color(*GOLD)
        pdf.multi_cell(pdf.epw, 8.5, t, align='R')
    pdf.set_draw_color(*GOLD); pdf.set_line_width(0.4)
    y = pdf.get_y() + 1
    pdf.line(pdf.l_margin, y, pdf.l_margin + pdf.epw, y)
    pdf.ln(5); pdf.set_text_color(*DARK)

def h2(t):
    _ensure(26)
    pdf.ln(1.5)
    pdf.start_section(t, 1)
    pdf.ln(2); pdf.set_text_color(*DARK)

def h3(t):
    _ensure(18)
    pdf.ln(1)
    pdf.set_font('Amiri', 'B', 11)
    pdf.set_text_color(*GOLD2)
    pdf.multi_cell(pdf.epw, 6.5, t, align='R')
    pdf.set_text_color(*DARK)
    pdf.ln(1)

def p(t):
    _ensure(8)
    pdf.set_font('Amiri', '', 10.8)
    pdf.multi_cell(pdf.epw, 6.1, t, align='R')
    pdf.ln(1.6)

def bullets(items):
    for it in items:
        _ensure(9)
        pdf.set_font('Amiri', '', 10.8)
        pdf.multi_cell(pdf.epw - 5, 6.1, '•  ' + it, align='R')
        pdf.ln(0.4)
    pdf.ln(1.2)

def ttable(headers, rows, widths=None, aligns=None, fs=9.3):
    _ensure(24)
    pdf.set_font('Amiri', '', fs)
    pdf.set_text_shaping(True)
    pdf.set_draw_color(180, 170, 150)
    pdf.set_line_width(0.2)
    if aligns is None:
        aligns = tuple(['C'] * len(headers))
    hs = FontFace(family='Amiri', emphasis='BOLD', size_pt=fs, color=(255, 255, 255), fill_color=HDR_BG)
    with pdf.table(col_widths=widths, text_align=aligns, headings_style=hs,
                   line_height=5.7, padding=1.3, borders_layout=TableBordersLayout.ALL,
                   repeat_headings=1, cell_fill_color=ROW_ALT, cell_fill_mode='ROWS') as table:
        hr = table.row()
        for hd in headers:
            hr.cell(hd)
        for row in rows:
            r = table.row()
            for c in row:
                r.cell('' if c is None else str(c))
    pdf.ln(3)

def _is_ar(t):
    return any('\u0600' <= c <= '\u06ff' for c in t)

def code(lines, title=None):
    if title:
        _ensure(12)
        pdf.set_font('Amiri', 'B', 9.8)
        pdf.set_text_color(*GOLD2)
        pdf.multi_cell(pdf.epw, 5.4, title, align='R')
        pdf.set_text_color(*DARK)
    # prepare wrapped lines with measured width (LTR mono / RTL Amiri)
    maxw = pdf.epw - 4
    out = []
    for raw in lines:
        ln = raw.replace('\t', '    ')
        if not ln.strip():
            out.append(('blank', ''))
            continue
        if _is_ar(ln):
            pdf.set_font('Amiri', '', 9.8); pdf.set_text_shaping(True)
            h, al, fnt = 5.3, 'R', 'ar'
        else:
            pdf.set_font('Mono', '', 8.3); pdf.set_text_shaping(False)
            h, al, fnt = 4.1, 'L', 'mo'
        first = True
        while True:
            w = pdf.get_string_width(ln)
            if w <= maxw or not ln.strip():
                out.append((fnt, ln if fnt == 'ar' else ln))
                out[-1] = (fnt, ln, h, al, first)
                break
            # cut at measured position
            lo, hi = 1, len(ln)
            while lo < hi:
                mid = (lo + hi + 1) // 2
                if pdf.get_string_width(ln[:mid]) <= maxw:
                    lo = mid
                else:
                    hi = mid - 1
            out.append((fnt, ln[:lo], h, al, first))
            ln = '  ' + ln[lo:]
            first = False
    # draw: keep at least 6 lines together, never split a 1-4 line block
    i = 0
    n = len(out)
    while i < n:
        _ensure(6)
        pdf.set_fill_color(*CODE_BG)
        pdf.set_x(pdf.l_margin)
        pdf.set_draw_color(210, 205, 195)
        pdf.set_line_width(0.15)
        item = out[i]
        if item[0] == 'blank':
            pdf.cell(pdf.epw, 2.4, '', fill=True)
            i += 1
            continue
        fnt, txt, h, al, first = item
        if fnt == 'ar':
            pdf.set_font('Amiri', '', 9.8); pdf.set_text_shaping(True)
        else:
            pdf.set_font('Mono', '', 8.3); pdf.set_text_shaping(False)
        pdf.multi_cell(pdf.epw, h, txt, fill=True, align=al, border=0)
        i += 1
    pdf.ln(2.5)

def flow(items, box_w=44, box_h=13, gap=7):
    # مخطط انسيابي أفقي من اليمين إلى اليسار
    _ensure(box_h + 12)
    n = len(items)
    total = n * box_w + (n - 1) * gap
    x = pdf.l_margin + (pdf.epw - total) / 2 + total - box_w  # first item at far right (RTL)
    y = pdf.get_y() + 2
    pdf.set_line_width(0.25)
    for idx, label in enumerate(items):
        pdf.set_fill_color(*BOX_BG)
        pdf.set_draw_color(90, 110, 150)
        if idx == 0:
            pdf.set_fill_color(235, 240, 250)
        pdf.rect(x, y, box_w, box_h, 'DF')
        pdf.set_xy(x, y)
        pdf.set_font('Amiri', '', 8.6)
        pdf.set_text_color(*DARK)
        pdf.multi_cell(box_w, 4.6, label, align='C')
        if idx < n - 1:
            ax1 = x - gap + 0.8
            ax2 = x - 0.8
            ay = y + box_h / 2
            pdf.set_draw_color(70, 90, 130)
            pdf.line(ax2, ay, ax1, ay)
            pdf.set_fill_color(70, 90, 130)
            pdf.polygon([(ax1, ay), (ax1 + 2.6, ay - 1.5), (ax1 + 2.6, ay + 1.5)], 'F')
        x -= (box_w + gap)
    pdf.set_y(y + box_h + 5)
    pdf.set_text_color(*DARK)

def seq(lanes, steps, lane_w=46):
    # مخطط تسلسل: lanes = أسماء الأطراف (يمين←يسار), steps = (فهرس_من, فهرس_إلى, نص)
    n = len(lanes)
    total = n * lane_w + (n - 1) * (EPW - n * lane_w) / (n - 1) if n > 1 else lane_w
    xs = []
    x0 = pdf.l_margin
    span = (pdf.epw - lane_w) / (n - 1) if n > 1 else 0
    for i in range(n):
        xs.append(x0 + i * span)
    _ensure(16 + len(steps) * 11)
    y = pdf.get_y() + 3
    pdf.set_font('Amiri', 'B', 9.5)
    for i, ln_name in enumerate(lanes):
        pdf.set_fill_color(*BOX_BG)
        pdf.set_draw_color(90, 110, 150)
        pdf.rect(xs[i], y, lane_w, 9, 'DF')
        pdf.set_xy(xs[i], y)
        pdf.multi_cell(lane_w, 4.5, ln_name, align='C')
    top = y + 9
    bottom = top + len(steps) * 11 + 4
    pdf.set_draw_color(200, 200, 200)
    pdf.set_line_width(0.2)
    for i in range(n):
        pdf.line(xs[i] + lane_w / 2, top, xs[i] + lane_w / 2, bottom)
    yy = top + 3
    pdf.set_line_width(0.3)
    for a, b, label in steps:
        pdf.set_draw_color(70, 90, 130)
        x1, x2 = xs[a] + lane_w / 2, xs[b] + lane_w / 2
        pdf.line(x1, yy, x2, yy)
        d = 1 if x2 > x1 else -1
        pdf.set_fill_color(70, 90, 130)
        pdf.polygon([(x2, yy), (x2 - 2.6 * d, yy - 1.4), (x2 - 2.6 * d, yy + 1.4)], 'F')
        lx = min(x1, x2)
        pdf.set_xy(lx, yy - 4.6)
        pdf.set_font('Amiri', '', 8.4)
        pdf.set_text_color(*GOLD2)
        pdf.multi_cell(abs(x2 - x1), 4.4, label, align='C')
        pdf.set_text_color(*DARK)
        yy += 11
    pdf.set_y(bottom + 4)

def note(t):
    _ensure(14)
    pdf.set_fill_color(252, 246, 232)
    pdf.set_draw_color(*GOLD)
    pdf.set_line_width(0.25)
    pdf.set_font('Amiri', '', 10)
    x = pdf.l_margin
    y = pdf.get_y()
    pdf.multi_cell(pdf.epw, 6, t, border=1, fill=True, align='R')
    pdf.ln(2)

def spacer(h=3):
    pdf.ln(h)

# ================= الغلاف =================
def cover():
    pdf.add_page()
    pdf.set_y(45)
    pdf.set_font('Amiri', 'B', 26)
    pdf.set_text_color(*GOLD)
    pdf.multi_cell(pdf.epw, 13, 'شلونكم چات IQ', align='C')
    pdf.ln(2)
    pdf.set_font('Amiri', 'B', 17)
    pdf.set_text_color(*DARK)
    pdf.multi_cell(pdf.epw, 9, 'الوثيقة التقنية الداخلية الشاملة', align='C')
    pdf.ln(3)
    pdf.set_draw_color(*GOLD); pdf.set_line_width(0.5)
    pdf.line(pdf.l_margin + 45, pdf.get_y(), pdf.l_margin + pdf.epw - 45, pdf.get_y())
    pdf.ln(6)
    pdf.set_font('Amiri', '', 11.5)
    pdf.multi_cell(pdf.epw, 6.5,
        'توثيق مرجعي كامل للبنية والشبكة وقاعدة البيانات والإشعارات والمكالمات الصوتية\nوالألعاب وبناء النسخ والنشر — مُراجَع مقابل الكود المصدري الحالي',
        align='C')
    pdf.ln(14)
    rows = [
        ('إصدار التطبيق', '1.1.0+2  (com.shlonkum.chat.shlonkum_chat_iq)'),
        ('تاريخ الوثيقة', '20 كانون الأول (ديسمبر) 2026'),
        ('مراجعة الوثيقة', '2 (إعادة بناء كاملة: جداول + فهرس + رسوم + تدقيق)'),
        ('إعداد', 'Atheer Sami — مالك المشروع'),
        ('التصنيف', 'سرية داخلية — لا يُنشر خارج فريق الصيانة'),
    ]
    y = pdf.get_y()
    for k, v in rows:
        pdf.set_font('Amiri', 'B', 11); pdf.set_text_color(*GOLD2)
        pdf.set_x(pdf.l_margin + 34)
        pdf.cell(40, 7.6, k + ':', align='R')
        pdf.set_font('Amiri', '', 11); pdf.set_text_color(*DARK)
        pdf.cell(pdf.epw - 74, 7.6, v, align='R')
        pdf.ln(8.4)
    pdf.set_y(-40)
    pdf.set_fill_color(252, 246, 232)
    pdf.set_draw_color(*GOLD)
    pdf.set_font('Amiri', 'B', 11)
    pdf.set_text_color(*GOLD2)
    pdf.multi_cell(pdf.epw, 8, '⚠ سرية داخلية — هذه الوثيقة لا تُنشر علناً ولا تُسلَّم لأي طرف خارج فريق الصيانة.\nسياسة الخصوصية العامة ملف مستقل تماماً (docs/privacy_policy_updated.md).', border=1, fill=True, align='C')
    pdf.set_text_color(*DARK)

# ================= فهرس المحتويات =================
def render_toc(pdf, outline):
    pdf.set_font('Amiri', 'B', 16)
    pdf.set_text_color(*GOLD)
    pdf.multi_cell(pdf.epw, 9, 'فهرس المحتويات', align='R')
    pdf.set_draw_color(*GOLD)
    pdf.line(pdf.l_margin, pdf.get_y(), pdf.l_margin + pdf.epw, pdf.get_y())
    pdf.ln(4)
    pdf.set_text_color(*DARK)
    for sec in outline:
        lvl = sec.level
        indent = 8 if lvl == 0 else 16
        pdf.set_font('Amiri', 'B' if lvl == 0 else '', 11 if lvl == 0 else 10)
        title = sec.name
        tw = pdf.get_string_width(title)
        pn = str(sec.page_number)
        pdf.set_x(pdf.l_margin + indent)
        pdf.cell(pdf.epw - indent - 14, 6.4, title, align='R')
        # dotted leader
        pdf.set_font('Amiri', '', 9)
        pdf.set_text_color(150, 150, 150)
        pdf.cell(8, 6.4, '....', align='C')
        pdf.set_text_color(*DARK)
        pdf.set_font('Amiri', 'B' if lvl == 0 else '', 10)
        pdf.cell(6, 6.4, pn, align='L')
        pdf.ln(6.4)

# ================= 1. نظرة عامة =================
def sec1():
    h1('1. نظرة عامة على التطبيق')
    p('«شلونكم چات IQ» تطبيق دردشة عراقي للأندرويد مبني بـ Flutter، يعتمد على Supabase (قاعدة بيانات PostgreSQL مُدارة + تخزين ملفات) كخدمة خلفية مركزية، وCloudflare Workers كوسيط شبكي، وFirebase Cloud Messaging للإشعارات. تسجيل الدخول يكون عبر رقم شخصي من 12 خانة يبدأ بـ 0720 (يُولَّد عشوائياً) وكلمة مرور — لا يوجد تسجيل برقم هاتف ولا SMS.')
    ttable(['البند', 'القيمة (موثقة من الكود)'], [
        ('إطار العمل', 'Flutter 3.35.7 / Dart 3.9.2 (مثبتة في CI عبر subosito/flutter-action@v2)'),
        ('إصدار التطبيق', '1.1.0+2 — pubspec.yaml'),
        ('اسم الحزمة', 'com.shlonkum.chat.shlonkum_chat_iq'),
        ('الملف الرئيسي', 'lib/iq_NEW_secure.dart (≈18.8 ألف سطر) + 6 ملفات part'),
        ('الخدمة الخلفية', 'Supabase — فرانكفورت، ألمانيا (مشروع iavj…wptl)'),
        ('الوسيط', 'Cloudflare Workers: iq-api (توجيه/مساعد ذكي) + iq-push (إشعارات)'),
        ('الإشعارات', 'FCM HTTP v1 (توكن لكل جهاز، حذف التوكنات غير الصالحة)'),
        ('المكالمات', 'WebRTC مباشر P2P + خوادم STUN من Google (بدون TURN حالياً)'),
        ('الإعلانات', 'Google AdMob (وضع اختبار مفعّل حالياً في الكود: kAdsTestMode)'),
        ('النشر', 'GitHub Actions — APK + AAB (توقيع release من GitHub Secrets)'),
    ], widths=(42, 136), aligns=('R', 'R'))
    h2('1.1 تصحيحات مهمة على أوصاف شائعة')
    bullets([
        'التطبيق يعتمد على خادم مركزي مُدار (Supabase) وليس «بدون خادم مركزي» — صحيح أن المشروع لا يملك خادماً خاصاً، لكن قاعدة البيانات والتخزين مركزيان.',
        'المكالمات: الصوت فقط ينتقل مباشرة بين الهاتفين عند نجاح P2P؛ أما إشارات المكالمة (SDP/ICE) والحالة فتمر عبر جدول iq_calls في Supabase، وطلب الاتصال الأولي يمر عبر خوادم STUN من Google. عند إضافة TURN مستقبلاً سيمر الصوت (المشفّر) عبر خادم ترحيل.',
        'المساران الشبكيان (وسيط Worker + اتصال مباشر بـ Supabase) يعتمدان معاً على Supabase نفسه، فلا يُعد أحدهما «ضماناً» لاستمرارية الخدمة إذا تعطلت Supabase.',
        '«كل الاتصالات تمر عبر ApiClient» غير دقيق: ApiClient يغطي REST/RPC والتخزين؛ أما FCM (إشعارات), WebRTC (مكالمات), AdMob (إعلانات), Groq عبر وسيط /ai (المساعد الذكي), Google Fonts (خطوط), Open-Meteo/BigDataCloud/er-api (أدوات) — فكلها اتصالات خارج ApiClient.',
    ])
    h2('1.2 كيف تُقرأ هذه الوثيقة')
    p('كل ادعاء في هذه الوثيقة مستند إلى ملف مصدر محدد في المستودع، وما لم يُتحقق منه مباشرة من الإنتاج أُشير إليه صراحة. قسم «18. ادعاءات غير مُتحقق منها» يجمعها كاملة.')

# ================= 2. هيكل المستودع =================
def sec2():
    h1('2. هيكل المستودع وشجرة الملفات')
    ttable(['المسار', 'الوظيفة'], [
        ('lib/iq_NEW_secure.dart', 'الملف الرئيسي: الواجهات، ApiClient، LocalStore، Push، الشات، الإدارة، الألعاب (≈18.8 ألف سطر)'),
        ('lib/sfx.dart', 'part — الأصوات والمؤثرات (≈1.5 ألف سطر)'),
        ('lib/call_voice.dart', 'part — محرك المكالمات الصوتية كاملاً (CallEngine/Watcher/Screen/رنين)'),
        ('lib/game_memory.dart', 'part — لعبة الذاكرة (تحدٍّ عبر الخادم)'),
        ('lib/game_dominoes.dart', 'part — الدومينو (تحدٍّ عبر الخادم)'),
        ('lib/game_bubbles.dart', 'part — الفقاعات (تحدٍّ عبر الخادم)'),
        ('lib/game_snakes.dart', 'part — الأفعى والسلالم (تحدٍّ عبر الخادم)'),
        ('lib/src/core/iq_core.dart', 'منطق نقي قابل للاختبار: تطبيع البحث، التحقق من الرقم/كلمة السر، منطق الأفعى والسلالم'),
        ('pubspec.yaml', 'الاعتماديات والإصدارات (لا تُنشر — publish_to: none)'),
        ('.github/workflows/build.yml', 'خط البناء الكامل (≈360 سطراً) — APK + AAB'),
        ('supabase/voice_calls.sql', 'جدول المكالمات iq_calls + سياسات RLS'),
        ('supabase/voice_calls_trigger.sql', 'مشغّل إشعار المكالمات iq_call_notify'),
        ('supabase/production_functions_backup.sql', 'نسخة احتياطية لدوال قاعدة البيانات (iq_enter, iq_recover, iq_renew…)'),
        ('supabase/games_security.sql', 'إغلاق الكتابة المباشرة على جداول الألعاب (RPC فقط)'),
        ('supabase/questions_batch_*.sql', 'بنك أسئلة التحدي (4 دفعات + dedup)'),
        ('docs/', 'التوثيق: migrations.md, release.md, security-checklist.md, هذا الـPDF, سياسة الخصوصية'),
    ], widths=(58, 120), aligns=('L', 'R'))
    note('ملاحظة بنية: ملفات part تبدأ بـ part of \'main.dart\'; وخط البناء ينسخ iq_NEW_secure.dart إلى lib/main.dart قبل flutter create. نسيان سطر part of يكسر البناء (حدث فعلاً — انظر القسم 15).')

# ================= 3. الاعتماديات =================
def sec3():
    h1('3. الاعتماديات (pubspec.yaml) — الإصدارات والأغراض')
    ttable(['الحزمة', 'الإصدار', 'الغرض'], [
        ('http', '^1.2.2', 'REST/RPC عبر ApiClient'),
        ('shared_preferences', '^2.3.3', 'بيانات الجلسة غير الحساسة (الاسم، الرقم، جهات الاتصال)'),
        ('flutter_secure_storage', '^9.2.4', 'تخزين توكن الجلسة مشفراً (مفتاح iqToken)'),
        ('firebase_core / firebase_messaging', '^3.8.1 / ^15.1.6', 'تهيئة FCM واستلام الإشعارات'),
        ('flutter_local_notifications', '^18.0.1', 'قناة إشعار المكالمات iq_calls (ملء الشاشة + صوت)'),
        ('flutter_webrtc', '^0.12.4', 'المكالمات الصوتية P2P (SDP/ICE/صوت)'),
        ('record', '^6.2.1', 'تسجيل الرسائل الصوتية + طلب إذن الميكروفون'),
        ('audioplayers', '^6.1.0', 'تشغيل نغمة الرنين الاحتياطية داخل التطبيق'),
        ('vibration', '^2.0.0', 'اهتزاز الرنين الوارد'),
        ('image_picker / file_picker', '^1.1.2 / ^8.1.2', 'اختيار الصور والملفات للمرفقات'),
        ('video_player', '^2.9.2', 'تشغيل المرفقات المرئية'),
        ('url_launcher', '^6.3.1', 'فتح رابط سياسة الخصوصية في شاشة الدخول'),
        ('geolocator / flutter_compass', '^13.0.1 / ^0.8.0', 'الطقس، القبلة، مواقيت الصلاة، إرسال الموقع'),
        ('adhan / hijri', '^2.0.0 / ^3.0.1', 'حساب مواقيت الصلاة والتاريخ الهجري'),
        ('google_fonts', '^6.2.1', 'خطوط Almarai/El Messiri (مع حزمة خطوط مرفقة في CI)'),
        ('android_id', '^0.5.2+1', 'معرف الجهاز لحد 3 حسابات (يُخزَّن SHA-256 فقط)'),
        ('google_mobile_ads', '^5.2.0', 'إعلانات AdMob + موافقة UMP'),
        ('qr_flutter', '^4.1.0', 'عرض الرقم الشخصي كـ QR'),
        ('flutter_lints / flutter_launcher_icons', '^4.0.0 / ^0.14.1', 'dev — قواعد التحليل وتوليد الأيقونة'),
    ], widths=(52, 30, 96), aligns=('L', 'C', 'R'))
    note('تثبيت الإصدارات: pubspec.yaml يثبّت نطاقات ^ مع pubspec.lock في CI (flutter pub get). القفل الدقيق للنسخ يتم عبر السجل عند كل بناء؛ لتثبيت صارم يُنصح بإيداع pubspec.lock (مهمة مؤجلة — القسم 17).')

# ================= 4. الثوابت والإعدادات =================
def sec4():
    h1('4. الثوابت والإعدادات في التطبيق')
    p('قيم مأخوذة من أعلى lib/iq_NEW_secure.dart. لأسباب سرية: المفتاح العام القابل للنشر ومعرفات AdMob تُذكر بدون قيمتها الكاملة — موجودة في الكود لأي صيانة.')
    ttable(['الثابت', 'القيمة / الوصف', 'الاستخدام'], [
        ('kApiBaseUrls', 'iq-api.a00072288.workers.dev ثم iavj…wptl.supabase.co', 'ترتيب تجربة المسارين (الوسيط أولاً ثم مباشر)'),
        ('kApiAnonKey', 'sb_publishable_… (مفتاح عام قابل للنشر)', 'ترويسة apikey لكل طلب — ليس سراً وليس وسيلة ثقة'),
        ('kAdminNumber', '072078311971', 'رقم الإدارة (إدارة شلونكم) — يثبت أعلى قائمة المحادثات'),
        ('kSystemNumber', '072000000001', 'نظام الإدارة للبلاغات والبث (لا تظهر محادثة شخصية فوقه)'),
        ('kSystemName', 'إدارة شلونكم چات-IQ', 'اسم حساب النظام المعروض'),
        ('kPrivacyUrl', 'https://ath4u8.github.io/shlonkum-privacy/', 'زر سياسة الخصوصية في شاشة التسجيل/الدخول'),
        ('kTablePrefix', 'iq_', 'بادئة كل جداول التطبيق (عزل عن مشاريع أخرى بنفس قاعدة Supabase)'),
        ('kOfflineAfterSeconds', '10', 'حد اعتبار المستخدم غير متصل بعد آخر نشاط'),
        ('kDailyCoins', '10', 'عملات المساعد الذكي اليومية (حد 10 رسائل/يوم على الخادم أيضاً)'),
        ('kInviteSeconds', '120', 'مدة صلاحية دعوة التحدي بالألعاب'),
        ('kAdsTestMode', 'true حالياً', 'إعلانات اختبار — تُقلب إلى false قبل النشر الفعلي'),
    ], widths=(38, 76, 64), aligns=('L', 'L', 'R'))

# ================= 5. ApiClient والشبكة =================
def sec5():
    h1('5. ApiClient والشبكة')
    p('ApiClient (سطر ≈983 في lib/iq_NEW_secure.dart) هو بوابة REST إلى PostgREST: قراءة جداول، كتابة، واستدعاء RPC. يدير مسارين: وسيط iq-api Worker أولاً ثم Supabase مباشرة كاحتياط.')
    h2('5.1 المهلات والمحاولات والطلبات المتوازية')
    ttable(['السلوك', 'التفاصيل (من الكود)'], [
        ('الاتصال', 'connectionTimeout = 8 ثوانٍ، idleTimeout = 4 ثوانٍ (HttpClient واحد مشترك)'),
        ('مهلة الطلب', '12 ثانية لـ REST/RPC · 40 ثانية للمساعد الذكي · 10 ثوانٍ للطلبات المتوازية'),
        ('الطلبات المتوازية (Hedged)', 'للقراءة GET فقط: يُطلق المسار الأول فوراً والمسار الثاني بعد 2500ms إن لم يصل رد (Timer في _hedgedGet). الكتابة لا تكون متوازية أبداً — تسلسلية عبر المسارين'),
        ('إعادة المحاولة', 'عند 5xx أو خطأ شبكة فقط إذا retrySafe/idempotent؛ غير الكتابة الآمنة ترمي ambiguous_network_error فوراً بدل إعادة محاولة قد تكرر العملية'),
        ('اختيار المسار المفضل', 'أي رد 2xx يجعل مساره هو المفضل (_preferred) للطلبات التالية'),
        ('ساعة الخادم', 'تُحسب إزاحة الساعة من ترويسة Date لكل رد (clockOffset)'),
    ], widths=(46, 132), aligns=('R', 'R'))
    h2('5.2 منع التكرار (Idempotency)')
    bullets([
        'التوليد: من العميل — iqSecureId() يولّد 16 بايت عشوائية آمنة (Random.secure) مرمزة base64url بدون حشو (~22 محرفاً) لكل طلب كتابة آمن.',
        'الإرسال: ترويسة Idempotency-Key + ترويسة X-Request-Id (قيمة جديدة لكل طلب) للتتبع.',
        'الخزن: لا يوجد خزن عميل للمفاتيح — المفتاح يُولَّد لكل استدعاء. التخزين والتحقق على الخادم (وسيط/دالة) — غير مُتحقق منه مباشرة لأن كود Worker غير موجود في المستودع (القسم 17: أولوية حفظه).',
        'الصراع المحتمل: إن نجحت الكتابة الأولى على مسار وتأخر ردها ثم جُرّبت على المسار الثاني، فالنتيجة تعتمد على فرض الخادم للمفتاح. إن لم يفرضها الخادم فقد يحدث تكرار — راجع قسم 18 (خطر موثق).',
        'الحد الفعلي في العميل: الكتابات غير الآمنة (retrySafe=false) لا تُعاد إطلاقاً عند غموض النتيجة، ما يمنع معظم حالات التكرار من جهة العميل.',
    ])
    h2('5.3 الترويسات والثقة')
    code([
        "headers = {",
        "  'apikey': kApiAnonKey,              // مفتاح عام قابل للنشر — ليس سراً",
        "  'Authorization': 'Bearer <anon-key>',",
        "  'x-iq-token': LocalStore.token,     // توكن الجلسة — وسيلة الثقة الفعلية",
        "  'Idempotency-Key': <iqSecureId()>,  // للكتابة الآمنة فقط",
        "  'X-Request-Id': <iqSecureId()>,     // لكل طلب",
        "}",
    ])
    bullets([
        'لماذا apikey ليس وسيلة ثقة: المفتاح العام مضمّن في كل نسخة APK ومتاح لأي مستخدم؛ اختيار مشروع قديم/جديد في الوسيط بناءً عليه يجعل التوجيه قابلاً للتزوير. التحقق الفعلي من الهوية يتم على الخادم عبر x-iq-token مقابل جدول الجلسات (دالة iq_me() security definer).',
        'حماية RLS/RPC: تُفرض داخل PostgreSQL نفسه، فهي متكافئة في المسارين (مباشر أو عبر وسيط). ما يضيفه الوسيط فقط: سجلات ومعدلات على مستواه — تجاوزه بالاتصال المباشر يتخطى تلك السجلات (خطر مقبول حالياً، موثق في القسم 17).',
        'الصلاحيات على الوسيط: يتجه الوسيط إلى Supabase بمفاتيح خاصة من متغيرات بيئة له (اسم المتغير فقط: SERVICE_ROLE أو ما يعادله — القيم في Cloudflare، غير موجودة في أي مستودع). غير مُتحقق منه مباشرة.',
    ])
    h2('5.4 دوال ApiClient العامة')
    ttable(['الدالة', 'الوظيفة'], [
        ('rpc(fn, args, {idempotent, idempotencyKey})', 'استدعاء دالة Postgres مع فشل آمن بين المسارين'),
        ('getRows / insertReturning / updateRows / deleteRows', 'CRUD على الجداول بالبادئة iq_'),
        ('askAssistant(question, history, requestId)', 'POST /ai على الوسيط -> Groq (مهلة 40 ثانية)'),
        ('renewSessionCheck / renewSession', 'تجديد/تحقق الجلسة عبر RPC iq_renew وتحديث التوكن محلياً'),
        ('imageUrl(name, baseIndex)', 'بناء رابط ملف في حاوية iq-images العامة'),
        ('diagnose(retry)', 'تشخيص المسارين وإصلاح المسار المفضل'),
    ], widths=(86, 92), aligns=('L', 'R'))

# ================= 6. التخزين المحلي والجلسة =================
def sec6():
    h1('6. التخزين المحلي والجلسة')
    h2('6.1 LocalStore — المفاتيح وما تُخزنه')
    ttable(['المخزن', 'المفتاح', 'المحتوى', 'متى يُحذف'], [
        ('SharedPreferences', 'name', 'الاسم المعروض', 'حذف الحساب / تسجيل خروج كامل'),
        ('SharedPreferences', 'personalNumber', 'الرقم الشخصي 0720…', 'حذف الحساب / تسجيل خروج كامل'),
        ('SharedPreferences', 'status', 'الحالة النصية', 'مثل أعلاه'),
        ('SharedPreferences', 'photoPath / photoName / photoSyncedPath', 'مسار الصورة محلياً واسمها وحالة المزامنة', 'مثل أعلاه'),
        ('SharedPreferences', 'contacts', 'نسخة مصغّرة من جهات الاتصال (JSON: name, friend_number, status, photo, last_seen, is_online, unread)', 'مثل أعلاه'),
        ('SharedPreferences', 'messages', 'محذوف دائماً عند الحفظ (p.remove) — الرسائل لا تُخزَّن محلياً', '—'),
        ('SharedPreferences', 'iqToken', 'محذوف دائماً عند الحفظ (p.remove) — لا يُخزن التوكن نصياً أبداً هنا', '—'),
        ('FlutterSecureStorage', 'iqToken', 'توكن الجلسة (مشفر)، مع قراءة تحققية بعد الكتابة (_saveToken)', 'clearSecure(): deleteAll عند الخروج'),
    ], widths=(34, 34, 82, 28), aligns=('L', 'L', 'R', 'R'))
    h2('6.2 backend التخزين الآمن بدقة')
    p('يُستخدم flutter_secure_storage 9.2.4 مع AndroidOptions(encryptedSharedPreferences: true). هذا يعني عملياً: التخزين يعتمد مكتبة Jetpack Security (EncryptedSharedPreferences) المبنية فوق Android Keystore — وليس مجرد encryptedSharedPreferences الافتراضي القديم. إضافة إلى ذلك يوجد تحقق قراءة بعد الكتابة: إذا اختلفت القيمة المقروءة تُعلَّم tokenPersisted=false ولا تُعتبر الجلسة محفوظة (يُطلب تسجيل دخول مجدداً عند الحاجة).')
    h2('6.3 دورة حياة الجلسة')
    bullets([
        'التوليد: توكن الجلسة تُنشئه دوال الخادم (iq_enter/iq_renew) — وليس العميل.',
        'التجديد: renewSessionCheck يستدعي RPC iq_renew؛ الرد الناجح يحمل توكناً جديداً يُحدَّث في التخزين الآمن (تدوير عند التجديد).',
        'التصنيف: iqClassifyRenewResult يفرّق valid/invalid/unknown؛ والأخطاء الصريحة (401/403 أو invalid_session/session_expired…) تعني جلسة لاغية.',
        'الإلغاء: iq_logout وiq_delete_account على الخادم يحذفان الجلسة (مصدرها production_functions_backup.sql)؛ محلياً clearSecure() يحذف كل التخزين الآمن.',
        'مدة الصلاحية الدقيقة على الخادم: غير مُتحقق منها مباشرة من الكود المتاح — يُنصح بتوثيقها من الإنتاج (القسم 18).',
    ])
    h2('6.4 مصير البيانات عند الخروج')
    ttable(['العنصر', 'عند تسجيل الخروج'], [
        ('التخزين الآمن (iqToken)', 'يُحذف كلياً (deleteAll)'),
        ('SharedPreferences (الاسم/الرقم/الصورة/جهات الاتصال)', 'تُمسح في مسار الخروج الكامل'),
        ('كاش الصور والمرفقات المؤقتة', 'ملفات مؤقتة في التطبيق — تُنظف مع مسح بيانات التطبيق؛ لا تنظيف فعّال مبرمج حالياً (فجوة موثقة)'),
        ('توكن FCM في iq_devices', 'يبقى مرتبطاً بالحساب حتى حذف الحساب أو تغيّر التوكن (انظر 18)'),
        ('إشعارات النظام الظاهرة', 'تُلغى الإشعارات النشطة عند الخروج (cancel)' ),
    ], widths=(60, 118), aligns=('R', 'R'))

# ================= 7. الحساب والأرقام الشخصية =================
def sec7():
    h1('7. الحساب والأرقام الشخصية (صيغة 0720)')
    h2('7.1 صيغة الرقم وقواعد التحقق')
    code([
        "// lib/src/core/iq_core.dart",
        "bool iqIsPersonalNumber(String v) =>",
        "    RegExp(r'^(0720\\d{8}|\\d{9})$').hasMatch(v.trim());   // 12 جديدة + 9 قديمة مؤقتاً",
        "bool iqIsNewPersonalNumber(String v) =>",
        "    RegExp(r'^0720\\d{8}$').hasMatch(v.trim());            // الصيغة الجديدة فقط",
    ])
    bullets([
        'المستخدم لا يكتب رقماً عند التسجيل: يُولَّد عشوائياً 0720 + 8 خانات على الخادم (iq_enter) مع فحص تفرد.',
        'الترحيل (نُفّذ في الإنتاج بتاريخ 2026-12): كل رقم قديم 9 خانات صار 0720 + آخر 8 خانات: \'0720\' || substr(old, 2, 8) — مثال: 278311971 -> 072078311971، و000000001 -> 072000000001.',
        'نتيجة الترحيل المتحقق منها (استعلام المستخدم): profiles_new_12 = 9، profiles_old_9 = 0، messages_old_9 = 0، contacts_old_9 = 0.',
        'قبول الصيغة القديمة 9 خانات في iqIsPersonalNumber هو مرحلة انتقالية لمساعدة الإدخالات القديمة، ويُخطط حصرها بالصيغة الجديدة (القسم 17).',
    ])
    h2('7.2 كلمة المرور واسترداد الحساب')
    code([
        "bool iqIsStrongPassword(String pw) {",
        "  if (pw.length < 8 || pw.length > 128) return false;",
        "  return pw.contains(RegExp(r'[A-Z]')) && pw.contains(RegExp(r'[0-9]'))",
        "      && pw.contains(RegExp(r'[^A-Za-z0-9]'));",
        "}",
    ])
    bullets([
        'سياسة العميل: 8–128 محرفاً + حرف كبير + رقم + رمز. مفتاح الاسترداد يُعرض مرة واحدة عند التسجيل، ويُخزن على الخادم كبصمة أحادية الاتجاه فقط.',
        'خوارزمية التجزئة على الخادم ومعاملاتها (bcrypt/argon2/pgcrypto…): غير مُتحققة مباشرة من المستودع — تُوثَّق من الإنتاج (القسم 18).',
        'الاسترداد: RPC iq_recover + iq_make_recovery_key لتدوير المفتاح؛ فقدان كلمة السر والمفتاح معاً = فقدان الحساب (لا يوجد بريد أو هاتف مرتبط).',
    ])
    h2('7.3 حدود المحاولات ومنع إساءة التسجيل')
    ttable(['الحد', 'القيمة', 'النطاق', 'المصدر'], [
        ('حسابات لكل جهاز', '3', 'لكنّهاش Android ID بصمة SHA-256 (الأصل لا يُخزَّن؛ إعادة تعيين المعرف أصعب من المعرّف العادي لكنها ممكنة نظرياً بتغيير النظام)', 'iq_enter + iq_device_accounts'),
        ('تسجيلات جديدة', '300 / ساعة', 'عالمياً على الخادم', 'iq_enter'),
        ('فشل دخول', '8 محاولات', 'لكل حساب (iq_login_fails) — خطر قفل حساب ضحية بمحاولات متعمدة موثق كخطر', 'iq_enter'),
        ('رسائل المساعد', '10 / يوم', 'لكل مستخدم (عدّاد يومي بتوقيت بغداد iqBaghdadDay)', 'iq_ask'),
    ], widths=(36, 22, 82, 38), aligns=('R', 'C', 'R', 'L'))

# ================= 8. قاعدة البيانات =================
def sec8():
    h1('8. قاعدة البيانات — الجداول الرئيسية')
    p('كل الجداول بالبادئة iq_. الكشف أدناه من قائمة الأعمدة الفعلية (استعلام information_schema في الإنتاج) ومن ملفات SQL في المستودع.')
    ttable(['الجدول', 'أعمدة الأرقام الشخصية', 'الوظيفة'], [
        ('iq_profiles', 'personal_number', 'الملف الشخصي: الاسم، الحالة، الصورة، الحضور'),
        ('iq_secrets', 'personal_number', 'كلمة السر والمفاتيح (بصمات أحادية الاتجاه)'),
        ('iq_sessions', 'personal_number', 'جلسات الدخول (توكن لكل جلسة)'),
        ('iq_contacts', 'owner_number, friend_number', 'جهات اتصال كل مستخدم'),
        ('iq_messages', 'sender_number, receiver_number', 'الرسائل والمرفقات'),
        ('iq_groups / iq_group_members', 'creator_number / member_number', 'المجموعات وأعضاؤها'),
        ('iq_devices / iq_device_tokens', 'personal_number', 'توكنات FCM لكل جهاز'),
        ('iq_device_accounts', 'personal_number', 'ربط الحسابات ببصمة الجهاز (حد 3)'),
        ('iq_typing', 'sender_number, receiver_number', 'مؤشرات الكتابة اللحظية'),
        ('iq_find_log', 'personal_number', 'سجل البحث عن المستخدمين'),
        ('iq_calls', 'caller, callee', 'إشارة المكالمات الصوتية (القسم 10)'),
        ('iq_game_challenges / iq_game_moves', 'challenger/challenged/winner, player/turn', 'تحديات الألعاب وحركاتها'),
        ('iq_game_trivia_starts', 'player_number', 'بدء جولات التحدي المعرفي'),
        ('iq_questions', '—', 'بنك أسئلة التحدي (1890 سؤالاً فعّالاً بعد dedup — تحقق استعلام إنتاج 2026-12)'),
    ], widths=(44, 46, 88), aligns=('L', 'L', 'R'))
    h2('8.1 سياسات الوصول')
    bullets([
        'RLS مفعّل على الجداول؛ الحماية تعتمد iq_me() security definer التي تتحقق من x-iq-token مقابل iq_sessions.',
        'الألعاب: games_security.sql أغلق الكتابة المباشرة — التعديل عبر RPC فقط (iq_challenge_create/respond/cancel, iq_game_forfeit, iq_xo_move, iq_mehibes_action, iq_trivia_*).',
        'حالة FORCE RLS والمنح EXECUTE الدقيق للدوال الحساسة: غير مُتحقَّق منهما مباشرة من الإنتاج (القسم 18) — يُنصح بتدقيق: select * from pg_policies وhas_table_privilege.',
        'قراءة iq_profiles: الوصف في سياسة الخصوصية يقول إن مستخدمي التطبيق لا يرون محادثات بعضهم؛ نطاق قراءة الملفات الشخصية العامة (الاسم/الحالة/الصورة) حالياً أوسع من اللازم — قيد إغلاق موثق في القسم 17.',
    ])


# ============================================================
def sec9():
    h1('9. مخطط جدول المكالمات iq_calls')
    p('المصدر: ملف supabase/voice_calls.sql في المستودع (نُفِّذ على الإنتاج). هذا هو الجدول الوحيد المسؤول عن إشارة المكالمات (Signaling) — لا يمر الصوت عبره.')
    code([
        "create table public.iq_calls (",
        "  id          uuid primary key default gen_random_uuid(),",
        "  caller      text not null,            -- رقم المتصل",
        "  callee      text not null,            -- رقم المستقبِل",
        "  channel     text not null,            -- معرف عشوائي iqSecureId()",
        "  status      text not null default 'ringing',",
        "  offer       text,                     -- SDP offer من المتصل",
        "  answer      text,                     -- SDP answer من المستقبِل",
        "  caller_ice  jsonb not null default '[]',  -- مرشحات ICE للمتصل",
        "  callee_ice  jsonb not null default '[]',  -- مرشحات ICE للمستقبِل",
        "  created_at  timestamptz not null default now()",
        ");",
        "create index iq_calls_callee_idx on iq_calls (callee, created_at);",
        "create index iq_calls_caller_idx on iq_calls (caller, created_at);",
        "alter table iq_calls enable row level security;",
    ], title='مخطط الجدول (voice_calls.sql)')
    bullets([
        "الحالات status: ringing / accepted / rejected / cancelled / ended / missed / failed.",
        "RLS مفعّل مع 4 سياسات (select/insert/update/delete) عبر iq_me():",
        "الإدراج يتطلب caller = iq_me() و callee !=  iq_me() و callee موجود في iq_profiles.",
        "التحديث والحذف للطرفين فقط (caller أو callee يساوي هوية الجلسة).",
        "المشغّل iq_call_notify_trg AFTER INSERT يستدعي عامل iq-push لإشعار المستقبِل (القسم 10).",
    ])
    note('مدة الاحتفاظ: لا يوجد حذف تلقائي في المخطط — صفوف المكالمات (بما فيها SDP/ICE القابلة لاستخراج IP منها) تبقى حتى تُحذف يدوياً. يوصى بمهمة تنظيف دورية تحذف الصفوف الأقدم من 24 ساعة — انظر المهام المؤجلة (القسم 17).')


def sec10():
    h1('10. سلسلة الإشعارات (Messages + Calls)')
    h2('10.1 المسار الكامل')
    flow([
        'إدراج صف في Supabase\n(iq_messages أو iq_calls)',
        'مشغّل Postgres\niq_push_notify / iq_call_notify',
        'عامل Cloudflare\niq-push (تحقق X-Webhook-Secret)',
        'FCM HTTP v1\n(توكن جهاز المستقبِل)',
        'هاتف المستقبِل\n(إشعار + توجيه داخلي)',
    ], box_w=31, box_h=16, gap=3.5)
    p('المشغّلان معرّفان في قاعدة البيانات (تحقق المستخدم من التعريف المُنتَج pg_get_functiondef): كل منهما استدعاء net.http_post إلى https://iq-push.a00072288.workers.dev/ مع ترويسة X-Webhook-Secret، والجسم {type: INSERT, table: iq_messages | iq_calls, schema: public, record: to_jsonb(new)}، بمهلة 5 ثوان، وأي فشل يرفع warning فقط فلا تُمنع عملية الحفظ.')
    h2('10.2 عامل iq-push (Cloudflare Worker)')
    bullets([
        "المسار: POST / -> التحقق من X-Webhook-Secret مقابل متغير بيئة WEBHOOK_SECRET، ثم فرع حسب payload.table.",
        "iq_messages: يقرأ اسم المرسل من iq_profiles، يجلب توكنات FCM من iq_devices لرقم المستقبِل، يرسل عبر FCM HTTP v1 (توكن خدمة Firebase من متغير FIREBASE_SERVICE_ACCOUNT، مصادقة RS256 JWT مع كاش للتوكن).",
        "iq_calls: نفس المنطق مع إشعار «مكالمة واردة» — أولوية HIGH و ttl 60 ثانية و channel_id: iq_calls و tag: call_<callId> و data: {type:'call', call_id, sender_number, channel}.",
        "تنظيف التوكنات: الرد 404/UNREGISTERED من FCM يؤدي إلى حذف التوكن من iq_devices (وصف المستخدم لعامل الإنتاج — غير مُتحقق منه مباشرة من كود مصدري لأن كود العامل غير محفوظ في المستودع).",
        "كود العامل غير موجود في المستودع — أولوية تشغيلية: حفظه في supabase/workers/ مع أمر نشر موثق (القسم 14).",
    ])
    h2('10.3 مثال FCM payload منقّح (لا يحمل بيانات حقيقية)')
    code([
        '{',
        '  "message": {',
        '    "token": "<FCM_TOKEN>",',
        '    "notification": {',
        '      "title": "\\u0645\\u0643\\u0627\\u0644\\u0645\\u0629 \\u0648\\u0627\\u0631\\u062f\\u0629",',
        '      "body": "\\u0645\\u0643\\u0627\\u0644\\u0645\\u0629 \\u0635\\u0648\\u062a\\u064a\\u0629 \\u0645\\u0646 <NAME>"',
        '    },',
        '    "android": {',
        '      "priority": "HIGH",',
        '      "ttl": "60s",',
        '      "notification": {',
        '        "channel_id": "iq_calls",',
        '        "tag": "call_<CALL_ID>",',
        '        "click_action": "FLUTTER_NOTIFICATION_CLICK"',
        '      }',
        '    },',
        '    "data": {',
        '      "type": "call",',
        '      "call_id": "<UUID>",',
        '      "sender_number": "<NUMBER>",',
        '      "channel": "<SECRET_ID>"',
        '    }',
        '  }',
        '}',
    ], title='هيكل الرسالة (قيم العناصر مُبدَّلة بعناصر نائبة)')
    bullets([
        "الإشعار يحمّل اسم المرسل في body ورقمه في data — يطابق ما تعلنه سياسة الخصوصية من بيانات إشعارات.",
        "مسار الإشعار في التطبيق: Push._routeFrom يقرأ type من data -> فرع call -> fetch صف iq_calls -> يتطلب status = ringing و callee = هويتي -> فتح شاشة المكالمة، مع إضافة call_id إلى CallWatcher.dismissed لمنع الازدواج.",
    ])
    h2('10.4 توفيق المهلة 45s مقابل ttl 60s')
    bullets([
        "التطبيق: مهلة رنين CallEngine.ringTimeout = 45 ثانية من فتح شاشة الاتصال عند المتصل.",
        "الإشعار: ttl = 60 ثانية في FCM، ومستقبِل CallWatcher يقبل الصفوف created_at خلال آخر 60 ثانية.",
        "الترتيب متسق: صف المكالمة «يُحكم» بانتهاء صلاحيته عند استلامه بعد أقصى 60 ثانية، وهو ما يغطي مهلة الرنين 45 ثانية بهامش 15 ثانية للشبكة. القبول بعد انتهاء مهلة الرنين: الحالة تكون قد تحولت إلى missed من طرف المتصل، فيظهر للمستقبِل «انتهت المكالمة» ولا يُنشأ اتصال.",
        "إصلاح ازدواج الإشعار: القناة iq_calls مضمونة الرنين + مفتاح tag = call_<id> يمنع تكديس إشعارات متعددة لنفس المكالمة.",
    ])
    h2('10.5 أذونات Android حسب إصدار النظام')
    ttable(
        ['الإذن/السلوك', 'الإصدار المطلوب', 'التنفيذ في التطبيق'],
        [
            ('POST_NOTIFICATIONS', 'Android 13+ (API 33)', 'طلب زمن التشغيل عند أول استخدام'),
            ('USE_FULL_SCREEN_INTENT', 'شاشة كاملة للمكالمة', 'إشعار HIGH + شاشة عند وصول مكالمة؛ يتطلب السماح من إعدادات على بعض الأجهزة'),
            ('RECORD_AUDIO', 'كل الإصدارات (زمني)', 'طلب قبل بدء WebRTC (hasPermission)'),
            ('قناة iq_calls', 'Android 8+ (API 26)', 'أنشئت عند تشغيل التطبيق: Importance.max + صوت + اهتزاز'),
            ('Autostart (شركات OEM)', 'Tecno/Honor وغيرها', 'قيود: بدء الشاشة الكاملة تلقائياً قد يتطلب تفعيل Autostart يدوياً — قيد مقبول وموثق'),
        ],
        widths=(52, 44, 82), aligns=('R', 'C', 'R'))
    note('تنبيه تشغيلي موثق: بعد تثبيت تحديث يجب فتح التطبيق مرة واحدة على كل جهاز كي تُنشأ قناة iq_calls الجديدة قبل أول مكالمة.')


def sec11():
    h1('11. المكالمات الصوتية (call_voice.dart + Signaling)')
    p('المكالمات صوتية عبر WebRTC (flutter_webrtc). الصوت مباشر P2P عند نجاح المرور عبر STUN فقط (Google STUN ×2) — لا TURN بعد، لذا قد تفشل المكالمة خلف NAT صارم. Signaling والبيانات الوصفية تمر عبر جدول iq_calls في Supabase. عند إضافة TURN مستقبلاً سيمر الصوت المشفر عبر خادم الترحيل — نسبة النجاح المستهدفة ~95% هي هدف تقديري وليست معلومة مُثبتة.')
    h2('11.1 تسلسل الإشارة عبر iq_calls')
    seq([
        'المتصل\nCallScreen',
        'iq_calls\n(Supabase)',
        'المستقبِل\nCallWatcher/شاشة',
    ], steps=[
        (0, 1, "insert {status:'ringing', offer: SDP, channel}"),
        (1, 2, 'iq_call_notify -> iq-push -> FCM (أو استطلاع 4s)'),
        (2, 1, "update {status:'accepted', answer: SDP}"),
        (0, 1, 'استطلاع كل 1.3s يقرأ answer'),
        (0, 1, "append ICE إلى caller_ice"),
        (2, 1, "append ICE إلى callee_ice"),
        (0, 2, 'اتصال P2P صوتي مباشر عبر STUN'),
        (0, 1, "update {status:'ended'} عند الإنهاء"),
    ], lane_w=44)
    h2('11.2 مكونات lib/call_voice.dart')
    ttable(
        ['المكوّن', 'المسؤولية', 'أبرز التفاصيل'],
        [
            ('CallEngine', 'إدارة حالة اتصال واحد', 'inCall guard؛ ringTimeout=45s؛ iceServers: Google STUN ×2؛ startOutgoing يُدرج صف iq_calls عبر insertReturning'),
            ('CallWatcher', 'اكتشاف المكالمات الواردة', 'استطلاع كل 4s (callee=me, ringing, آخر 60s)؛ try/catch/finally يضمن تحرير _busy بعد كل دورة (إصلاح خلل موثق)؛ dismissed Set مشترك لمنع الازدواج مع مسار الإشعار'),
            ('IqRingtone', 'نغمة رنين عبر قناة النظام', "MethodChannel 'iq_ringtone' (Android): load/current/reset/pick/playLoop/stopLoop — اختيار نغمة من الهاتف"),
            ('CallRing', 'رنين احتياطي داخل التطبيق', 'audioplayers + اهتزاز'),
            ('CallScreen', 'واجهة المكالمة', 'حالات wait/incoming/active/ended؛ كتم، مكبر، مؤقت مدة؛ _startPoll كل 1.3s؛ تبادل SDP/ICE؛ إنهاء يحدّث الحالة (cancelled إن كان المتصل ما يزال يرن، وإلا ended)'),
        ],
        widths=(30, 44, 104), aligns=('R', 'R', 'R'))
    h2('11.3 MainActivity وMethodChannel (من build.yml)')
    bullets([
        "بناء MainActivity بمرحلة CI (~110 أسطر): تفعيل full-screen للمكالمة الواردة + قناة نغمة الرنين.",
        "MethodChannel 'iq_ringtone' في MainActivity يتيح: قراءة النغمة الحالية، اختيار نغمة من الهاتف (RingtoneManager)، تشغيل حلقي وإيقاف — يستدعيها IqRingtone.",
        "ملف android/ غير مخزن في المستودع: بنيته تُنشأ في CI عبر flutter create ثم تُرقّع بالمراحل — لذلك أي تعديل أصلي يجب أن يدخل build.yml.",
    ])


# ============================================================
def sec12():
    h1('12. المحادثات والمجموعات والوسائط والإشراف')
    h2('12.1 الرسائل')
    bullets([
        'جدول iq_messages: sender_number, receiver_number وغيرها؛ الإرسال عبر RPC/REST مع ترويسة Idempotency-Key عند وجود مفتاح (من يولّده: العميل iqSecureId؛ فرض الخادم له: غير مُتحقق منه مباشرة).',
        'دون اتصال: التطبيق يحتفظ بقائمة انتظار محلية ويعيد المحاولة عند عودة الشبكة؛ الترتيب حسب وقت الإنشاء؛ منع التكرار بالمعرف.',
        'حالات التسليم والقراءة تعتمد على جداول/حقول الخادم — عناصر لا يملكها العميل وحده (قراءة كاملة للمخطط: انظر القسم 18 للفجوات).',
        'التعديل/الحذف/الرد/إعادة التوجيه: العناصر الموجودة فعلياً في الواجهة الحالية هي الإرسال والاستقبال والمرفقات؛ أي ميزة غير مذكورة هنا غير موجودة.',
    ])
    h2('12.2 المرفقات والوسائط')
    bullets([
        'الصور تُضغط قبل الرفع؛ الحد الأقصى وحدود الأنواع غير موثقة بقيمة رقمية في الكود (فجوة — القسم 18).',
        'التخزين الحالي: روابط ويب عامة — خطة الانتقال إلى تخزين خاص + روابط موقعة قصيرة العمر في القسم 17 (له أثر على الإصدارات القديمة التي ستبقى تفتح الروابط العامة).',
        'الصوتيات والملصقات عبر نفس مسار الرفع.',
    ])
    h2('12.3 المجموعات')
    bullets([
        'iq_groups (creator_number) + iq_group_members (group_id FK, member_number).',
        'الرسائل الجماعية تمر بنفس مسار iq_messages مع المجموعة كمرسل/مستقبل حسب المخطط الفعلي.',
        'حذف مجموعة: RPC iq_delete_group (منشئ المجموعة فقط).',
    ])
    h2('12.4 البحث وجهات الاتصال والحظر والبلاغات والإشراف')
    bullets([
        'البحث: iq_find_user (سجل البحث في iq_find_log)؛ جهات الاتصال: iq_add_friend / iq_remove_contact + iq_contacts محلياً (JSON مقتطع في LocalStore).',
        'الحظر: iq_block / iq_unblock / iq_my_blocks؛ البلاغات: iq_report / iq_report_action / iq_list_reports (إدارة).',
        'أدوات الإدارة: iq_admin_broadcast / iq_admin_send / iq_admin_list_groups / iq_admin_list_signups — لحساب الإدارة (رقم 072000000001).',
        'ملاحظة أمان: سياسة قراءة iq_profiles الحالية أوسع من اللازم (الاسم/الحالة/الصورة قابلة للقراءة العامة) — إغلاقها مهمة مؤجلة موثقة (القسم 17).',
    ])
    h2('12.5 جرد دوال RPC (مطابقة grep على production_functions_backup.sql)')
    ttable(
        ['المجال', 'الدوال'],
        [
            ('الحساب والجلسة', 'iq_enter, iq_renew, iq_logout, iq_check_password, iq_recover, iq_make_recovery_key, iq_delete_account'),
            ('الاجتماعي', 'iq_add_friend, iq_remove_contact, iq_block, iq_unblock, iq_my_blocks, iq_find_user, iq_report, iq_set_typing, iq_peer_state'),
            ('المجموعات', 'iq_delete_group, iq_admin_list_groups'),
            ('الإدارة', 'iq_admin_broadcast, iq_admin_send, iq_admin_list_signups, iq_list_reports, iq_report_action'),
            ('الجهاز', 'iq_register_device'),
            ('الملفات', 'iq_my_files, iq_notes_list'),
            ('الألعاب', 'iq_challenge_create, iq_challenge_respond, iq_challenge_cancel, iq_game_forfeit, iq_xo_move, iq_mehibes_action, iq_mehibes_hide, iq_trivia_start-like (iq_game_trivia_starts + iq_trivia_question_start/move/finish)'),
        ],
        widths=(36, 142), aligns=('R', 'R'))


def sec13():
    h1('13. الألعاب')
    h2('13.1 القائمة الرسمية الحالية')
    ttable(
        ['اللعبة', 'النوع', 'الأمان'],
        [
            ('تحدي المعرفي', 'تحدي عبر الخادم — بنك 1890 سؤالاً فعّالاً (بعد دمج 4 دفعات + dedup، تحقق استعلام إنتاج)', 'حركات الجولة عبر RPC iq_trivia_* ؛ إجابات الأسئلة تصله للعميل — خطر (انظر 13.3)'),
            ('أفعى وسلالم', 'تحدي عبر الخادم (iq_game_challenges/moves)', 'كل حركة عبر RPC مع تدقق الدور والفوز على الخادم'),
            ('دومينو', 'محلي + تحدي (part file)', 'نفس بنية التحدي'),
            ('فقاعات', 'محلي + تحدي (part file)', 'نفس بنية التحدي'),
            ('ذاكرة', 'محلي + تحدي (part file)', 'نفس بنية التحدي'),
            ('X-O', 'تحدي عبر الخادم (iq_xo_move)', 'تحقق الخادم من الدور والخانة والفوز'),
            ('المحيبس', 'تحدي عبر الخادم (iq_mehibes_action / iq_mehibes_hide)', 'RPC فقط بعد games_security.sql'),
        ],
        widths=(30, 62, 86), aligns=('R', 'R', 'R'))
    h2('13.2 ما يتحقق منه الخادم مقابل ما يوثق بالعميل')
    bullets([
        'الخادم: إنشاء التحدي/القبول/الإلغاء، تسلسل الأدوار (turn_number)، نتيجة الفوز (winner_number)، التحكيم بالاستسلام (iq_game_forfeit).',
        'العميل: رسم اللوحة والواجهة؛ لكن الإجابات/الأوراق التي تصله قد تكفي للتلاعب إذا كتبها مستخدم متقدم — الألعاب ليست ضد الجدار الناري الكامل.',
    ])
    h2('13.3 المخاطر المتبقية والخطة')
    bullets([
        'خطر موثق: إجابات أسئلة تحدي المعرفي تصبح مرئية للعميل (اختُبر واستُبعد حلاً فورياً) — الخطة: إخفاء عمود الإجابة حتى تقييم الخادم للجواب.',
        'مفاتيح أو أسرار داخل حزم العميل إن وجدت: خطة نقلها للخادم — التدقيق المطلوب مذكور في القسم 18.',
        'قفل الكتابة المباشرة على جداول الألعاب (games_security.sql) + RPC فقط يقلل التلاعب لكنه لا يمنع كلته إذا ظل سر اللعبة في العميل.',
    ])


def sec14():
    h1('14. البناء والنشر (GitHub Actions)')
    h2('14.1 مراحل build.yml بالترتيب')
    ttable(
        ['#', 'المرحلة', 'الوظيفة/ملاحظة'],
        [
            ('1', 'checkout / setup-java / flutter-action', 'Flutter 3.35.7 / Java ثابتة'),
            ('2', 'Pick new main.dart', 'نسخ iq_NEW_secure.dart -> lib/main.dart (لذا ملفات part تكتب part of main.dart)'),
            ('3', 'Backup root + Create Flutter structure', 'flutter create + إعادة pubspec و google-services.json'),
            ('4', 'Set Arabic app name + permissions', 'تسمية عربية + إذنات (INTERNET, VIBRATE, POST_NOTIFICATIONS, RECORD_AUDIO, locations)'),
            ('5', 'AdMob application id + Disable backup + Firebase', 'إعلانات (نمط اختبار حالياً) + إعداد Firebase'),
            ('6', 'Fix NDK + desugaring + MainActivity', 'NDK 27 + MainActivity (~110 أسطر: full-screen + ringtone)'),
            ('7', 'Signing + fonts + Get packages', 'توقيع من Secrets (أسماء فقط في الوثيقة) + خطوط عربية'),
            ('8', 'Analyze lib', 'غير حاجز (non-blocking) — لا يمنع الدمج عند فشله'),
            ('9', 'App Icon + assets + Maven mirror', 'توليد أيقونة + تحقق أصول + مرايا Maven عند 429'),
            ('10', 'Build APK + AAB (build-number=run_number)', 'رقم البناء = رقم الـrun'),
            ('11', 'Check AdMob + fingerprint', 'تحقق من الـid في manifest المدموج + طباعة بصمة التوقيع'),
            ('12', 'Upload artifacts', 'shlonkum-chat-iq-apk و shlonkum-chat-iq-aab'),
        ],
        widths=(8, 62, 108), aligns=('C', 'R', 'R'))
    h2('14.2 الفرق بين فحص PR وبناء main (تصحيح التعارض)')
    bullets([
        'كل فرع vibe/… يفتح draft PR -> تُشغَّل دورة البناء على الفرع (PR check). هذا البناء يثبت أن الفرع سليم قبل الدمج.',
        'بعد الدمج اليدوي إلى main يُشغَّل بناء ثانٍ على main — هو الذي يُعتمد كمصدر النسخة النهائية للمستخدمين (APK/AAB artifacts على main).',
        'التعارض القديم في التوثيق (وصف بناء واحد فقط) صُحّح هنا: بناءان مختلفان بالترتيب، ولا يُعلَّم «آمن للدمج» إلا بعد نجاح بناء PR، ونسخة المستخدم تأتي من بناء main.',
    ])
    h2('14.3 التوقيع والartifacts والرجوع')
    bullets([
        'التوقيع: keystore مخزن في GitHub Secrets (يُذكر الاسم فقط، لا القيمة)؛ بصمة SHA تُطبع في نهاية كل بناء.',
        'النسخة: build-number = رقم تشغيل الـWorkflow — يتزايد تلقائياً مع كل بناء.',
        'الرجوع (rollback): إعادة نشر APK/AAB من artifacts في تشغيل سابق ناجح — احتفظ بالروابط أو نزّلها دورياً؛ لا يوجد مسار نشر متجر رسمي بعد (تسجيل Play Console متوقف).',
    ])
    h2('14.4 أولوية تشغيلية: حفظ كود Workers في المستودع')
    bullets([
        'عامل iq-push (و iq-api إن وجد) يعملان على Cloudflare لكن كودهما غير موجود في المستودع.',
        'الخطة: إنشاء supabase/workers/iq-push.js + توثيق أمر النشر (wrangler deploy) وإصداره كأولوية تشغيلية — حتى يمكن الرجوع وتدقيق ما يعمل فعلاً.',
        'لا تدّعِ مطابقة الكود المحفوظ للمنشور إلا بعد نشره من المستودع نفسه.',
    ])


def sec15():
    h1('15. التشغيل والمراقبة والنسخ الاحتياطي')
    h2('15.1 المراقبة الحالية')
    bullets([
        'سجلات الشبكة: جدول net._http_response يسجل كل استدعاء webhooks (status_code وcontent) — يُستخدم حالياً لتشخيص الإشعارات والمكالمات.',
        'لا يوجد تتبع أعطال (Crashlytics/Sentry) — فجوة (القسم 17).',
        'لا يوجد تنبيه تلقائي لفشل الإشعارات أو المكالمات — الفحص يدوي عبر net._http_response وسجلات Cloudflare.',
    ])
    h2('15.2 مؤشرات الصحة الأساسية (مقترح)')
    bullets([
        'نسبة status_code=200 في آخر 100 استدعاء webhook.',
        'عدد رسائل FCM UNREGISTERED أسبوعياً (نظافة التوكنات).',
        'مكالمات بحالة failed/missed مقابل accepted.',
    ])
    h2('15.3 النسخ الاحتياطي والاستعادة')
    bullets([
        'قاعدة البيانات: نسخ Supabase الافتراضي + تصدير دوري (pg_dump أو نسخ Dashboard) — جداول الأسماء: production_functions_backup.sql محفوظ في المستودع.',
        'الملفات (Storage): تصدير دوري للمجلدات العامة.',
        'الدوال والإعدادات: production_functions_backup.sql (محدث يدوياً) + تصدير إعدادات Auth/Storage.',
        'الاستعادة: خطة موثقة باختبار استعادة دوري (جدول زمني مقترح شهرياً) — غير منفذة بعد.',
        'جرد الأسرار وخطة تدويرها: WEBHOOK_SECRET، FIREBASE_SERVICE_ACCOUNT، SUPABASE_KEY، مفتاح توقيع Android — تدوير دوري موصى به وخاصة بعد أي تسريب محتمل.',
    ])


def sec16():
    h1('16. مشاكل البناء والدروس المستفادة')
    ttable(
        ['المشكلة', 'السبب', 'الحل/الدرس'],
        [
            ('فشل بناء أول مكالمات (PR 47)', 'كُتب تعليق part of بدل التوجيه الفعلي', 'ملفات part يجب أن تبدأ بـ part of main.dart; — CI ينسخ الملف الرئيس إلى main.dart'),
            ('بناء main فشل بعد دمج إصلاح المكالمات', 'Maven Central رد 429 (قيود سحب)', 'مرايا Maven fallback في build.yml + إعادة تشغيل الـrun فكّت المشكلة — خلل بنية تحتية وليس كوداً'),
            ('CallWatcher يموت بعد أول دورة', 'return مبكر قبل تصفير _busy', 'النمط: try/catch/finally — التحرير في finally'),
            ('رسائل لا تصل عند التطبيق المغلق', 'DartPluginRegistrant غير مهيأ في الخلفية', 'تهيئته في المعالج الخلفي (PR 54)'),
            ('إشعار المكالمة بلا صوت', 'قناة إشعار منخفضة/خاطئة', 'قناة مخصصة iq_calls بImportance.max + channel_id في worker (PR 49)'),
            ('أسماء ألعاب تعرض أرقاماً قديمة', 'أرقام مكتوبة داخل الكود', 'إزالة الأرقام من الواجهة (PR 45/46)'),
            ('آرشيف ZIP بأدوات تاريخ وهمي', 'أدوات ضغط لا تحفظ تواريخ', 'استخدام أدوات تحفظ التواريخ أو تصحيحها قبل الرفع'),
            ('رنين متأخر على Tecno/Honor', 'منع بدء تلقائي (Autostart)', 'إعداد يدوي من المستخدم — قيد OEM مقبول وموثق'),
            ('أخطاء لغوية في وثائق سابقة', 'صياغة آلية', 'صُحّحت: «زمن التأخير» بدل «ملاعب التأخير»، «كمتغيرات بيئة» بدل «كسرولة بيئة»، MagicOS كلمة واحدة'),
        ],
        widths=(46, 52, 80), aligns=('R', 'R', 'R'))


def sec17():
    h1('17. المهام المؤجلة والمسار المستقبلي')
    ttable(
        ['المهمة', 'السبب/الحالة', 'الخطوة التالية'],
        [
            ('حصر iqIsPersonalNumber على 12 رقماً فقط', 'الانتقالية الحالية تقبل 9 أيضاً', 'بعد استقرار كل الأجهزة على 12'),
            ('تحديث production_functions_backup.sql لصيغة 0720', 'النسخة المحفوظة أقدم من الترحيل', 'تحديث النسخة بعد أول تشغيل ناجح'),
            ('حفظ كود Workers في المستودع', 'iq-push/iq-api غير محفوظين', 'supabase/workers/ + أمر نشر موثق'),
            ('TURN على VPS', 'المكالمات قد تفشل خلف NAT صارم', 'هدف تقديري ~95% نجاح — ليس معلومة مُثبتة؛ يتطلب قياساً قبل/بعد'),
            ('سجل تاريخ المكالمات', 'غير موجود', 'جدول log + واجهة'),
            ('مكالمات فيديو', 'غير موجود', 'تمديد WebRTC الحالي'),
            ('kAdsTestMode=false', 'حساب AdMob مرفوض حالياً', 'بعد موافقة AdMob'),
            ('تسجيل Play Console ($25)', 'متوقف بقرار المستخدم', 'حساب جديد جاهز جزئياً'),
            ('إلزام pubspec.lock', 'الاعتماديات بمدى ^', 'commit pubspec.lock'),
            ('مرفقات في تخزين خاص + روابط موقعة', 'الروابط الحالية عامة', 'خطة انتقال مع دعم الروابط القديمة'),
            ('إغلاق قراءة iq_profiles العامة', 'حقل الاسم/الصورة مكشوف أكثر من اللازم', 'سياسة قراءة محدودة أو منظر public_profiles'),
            ('حذف دوري لصفوف iq_calls القديمة', 'SDP/ICE تبقى للأبد', 'مهمة pg_cron يومية تحذف > 24 ساعة'),
        ],
        widths=(56, 52, 70), aligns=('R', 'R', 'R'))


def sec18():
    h1('18. ادعاءات غير مُتحقق منها من الإنتاج')
    p('قائمة صريحة بعناصر لا يمكن الجزم بها من الكود وحده؛ كل عنصر يحتاج تحققاً قبل اعتباره حقيقة.')
    ttable(
        ['الادعاء', 'كيف يُتحقق'],
        [
            ('فرض الخادم لمفاتيح Idempotency-Key على كل كتابة', 'اختبار: إرسال طلبين بنفس المفتاح ومقارنة الناتج'),
            ('TTL وتدوير وإلغاء توكن الجلسة على الخادم', 'قراءة iq_new_session/iq_renew/iq_logout في SQL الإنتاج'),
            ('خوارزمية تجزئة كلمة المرور ومعاملاتها', 'قراءة دوال iq_enter/iq_check_password'),
            ('FORCE RLS ومنح EXECUTE للدوال الحساسة', 'select * from pg_policies + has_table_privilege'),
            ('نطاق قراءة iq_profiles العامة فعلياً', 'استعلام بصفقة anon بدون توكن'),
            ('تدوير WEBHOOK_SECRET ومقاومة Replay', 'مراجعة Cloudflare + اختبار توقيت'),
            ('سلوك تنظيف توكنات FCM في عامل iq-push', 'حفظ كود العامل ومراجعته — الكود غير في المستودع'),
            ('مدة الاحتفاظ ببيانات المكالمات/SDP/ICE/IP', 'استعلام عمر الصفوف + أي مهمة تنظيف'),
            ('تنظيف الكاش/المرفقات عند تسجيل الخروج', 'مراجعة كود الخروج فعلياً'),
            ('نجاح TURN ~95%', 'هدف تقديري فقط — يتطلب قياساً فعلياً قبل/بعد'),
            ('إجابات الأسئلة مرئية للعميل في تحدي المعرفي', 'فحص payload أسئلة الجولة'),
        ],
        widths=(90, 88), aligns=('R', 'R'))


# ============================================================
def main():
    cover()
    pdf.add_page()
    pdf.insert_toc_placeholder(render_toc, pages=2)
    for fn in (sec1, sec2, sec3, sec4, sec5, sec6, sec7, sec8, sec9, sec10,
               sec11, sec12, sec13, sec14, sec15, sec16, sec17, sec18):
        fn()
    pdf.output(OUT)
    print('PAGES:', pdf.pages_count if hasattr(pdf, 'pages_count') else pdf.page)


if __name__ == '__main__':
    main()
