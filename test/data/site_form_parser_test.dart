import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/site_form_parser.dart';

void main() {
  test('站点表单解析下拉、文本和开关', () {
    const html = '''
<form action="/admin/readingConfig/45421" method="post">
  <input type="hidden" name="_token" value="token">
  <input type="hidden" name="_method" value="PUT">
  <div class="form-group">
    <label>首页小说过滤器</label>
    <div><select name="novel_filter_ori">
      <option value=""></option>
      <option value="0" selected>我全都要</option>
      <option value="1">日轻 only</option>
    </select></div>
  </div>
  <div class="form-group">
    <label>字体大小(px)</label>
    <div><input name="font_size" value="14" required></div>
  </div>
  <div class="form-group">
    <label>小说章节自动点赞 ON OFF</label>
    <div>
      <input class="auto_thumb_up" type="checkbox">
      <input type="hidden" name="auto_thumb_up" value="off">
    </div>
  </div>
</form>
''';
    final form = parseSiteFormPage(html);
    expect(form, isNotNull);
    expect(form!.action, '/admin/readingConfig/45421');
    expect(form.csrfToken, 'token');
    expect(form.fields.length, 3);
    expect(form.fields[0].key, 'novel_filter_ori');
    expect(form.fields[0].type, 'select');
    expect(form.fields[0].value, '0');
    expect(form.fields[0].options.map((option) => option.value), ['0', '1']);
    expect(form.fields[1].key, 'font_size');
    expect(form.fields[1].required, isTrue);
    expect(form.fields[2].key, 'auto_thumb_up');
    expect(form.fields[2].type, 'switch');
    expect(form.fields[2].value, 'off');
    expect(form.hiddenValues['_method'], 'PUT');
    expect(form.hiddenValues.containsKey('auto_thumb_up'), isFalse);
  });

  test('站点表单识别裁剪图片字段', () {
    const html = '''
<form action="/admin/novelApply" method="post">
  <input type="hidden" name="_token" value="token">
  <div class="form-group">
    <label>书名</label>
    <div><input name="title" value=""></div>
  </div>
  <div class="cropper-box">
    <div class="form-group">
      <label>搬运征得同意截图(仅搬运需填)</label>
      <div><div class="cropper-view"><input class="cropper-val" type="hidden" name="carry_img" value=""></div></div>
    </div>
  </div>
</form>
''';
    final form = parseSiteFormPage(html);
    expect(form, isNotNull);
    expect(form!.fields.length, 2);
    expect(form.fields.last.key, 'carry_img');
    expect(form.fields.last.type, 'image');
    expect(form.hiddenValues.containsKey('carry_img'), isFalse);
  });
}
