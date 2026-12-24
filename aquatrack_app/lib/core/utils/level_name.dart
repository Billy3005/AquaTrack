/// Vietnamese rank name for a level. The one list used by every screen.
String levelNameFor(int level) {
  if (level >= 50) return 'Thần nước';
  if (level >= 40) return 'Đại sư nước';
  if (level >= 30) return 'Bậc thầy nước';
  if (level >= 20) return 'Cao thủ nước';
  if (level >= 10) return 'Chiến binh nước';
  if (level >= 5) return 'Người uống đều';
  return 'Tân binh';
}
