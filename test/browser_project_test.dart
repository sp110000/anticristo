import 'package:test/test.dart';
import 'package:vierordt/services/code/browser_project.dart';

void main() {
  test('la edición web conserva el original y protege la suite', () {
    final project = BrowserProject.example();
    expect(project.canTest, isTrue);
    expect(() => project.edit('test/suma.test.js',''), throwsFormatException);
    const path = 'src/suma.js';
    final initial = project.original(path);
    project.edit(path, initial.replaceFirst('a - b','a + b'));
    expect(project.files.modified, contains(path));
    expect(project.original(path),initial);
    project.edit(path,initial);
    expect(project.files.modified,isEmpty);
    expect(() => project.edit('../escape',''),throwsFormatException);
  });
}
