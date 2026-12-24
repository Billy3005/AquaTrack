/// What the body map says about each part.
///
/// Percentages: Mitchell et al. 1945, as published by the USGS Water Science
/// School ("The Water in You"). The map shows general knowledge only. It must
/// never judge a person's organs from the drinks they logged.
class BodyPart {
  final String id;
  final String name;
  final int waterPercent;
  final String title;
  final String fact;

  const BodyPart(
    this.id,
    this.name,
    this.waterPercent,
    this.title,
    this.fact,
  );
}

const bodyParts = [
  BodyPart(
    'brain',
    'Não',
    73,
    'Não có một lớp đệm nước',
    'Dịch não tuỷ bao quanh, nâng đỡ và bảo vệ não.',
  ),
  BodyPart(
    'heart',
    'Tim',
    73,
    'Tim bơm máu đi khắp cơ thể',
    'Huyết tương, phần lỏng của máu, có khoảng 90% là nước.',
  ),
  BodyPart(
    'lungs',
    'Phổi',
    83,
    'Phổi chứa tỉ lệ nước cao nhất ở đây',
    'Mỗi lần thở ra, một ít nước rời cơ thể theo hơi thở.',
  ),
  BodyPart(
    'kidneys',
    'Thận',
    79,
    'Thận giữ cân bằng nước',
    'Uống nhiều hay ít, thận điều chỉnh lượng nước thải ra.',
  ),
  BodyPart(
    'muscles',
    'Cơ bắp',
    79,
    'Cơ bắp là kho nước lớn',
    'Cơ vừa nặng vừa nhiều nước, nên giữ một phần lớn nước của cơ thể.',
  ),
  BodyPart(
    'skin',
    'Da',
    64,
    'Da giúp cơ thể hạ nhiệt',
    'Khi trời nóng, mồ hôi bay hơi trên da và mang nhiệt đi.',
  ),
  BodyPart(
    'bones',
    'Xương',
    31,
    'Xương cũng có nước',
    'Gần một phần ba xương là nước.',
  ),
];
