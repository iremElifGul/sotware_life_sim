class Puzzle {
  const Puzzle(this.task, this.lines, this.bug, this.fix, {this.reward = 50});
  final String task;
  final List<String> lines;

  /// Hatalı satırın indeksi.
  final int bug;
  final String fix;
  final int reward;
}

const puzzles = [
  Puzzle('Listedeki sayıları topla.', [
    'int sum(List<int> list) {',
    '  var total = 0;',
    '  for (var i = 0; i <= list.length; i++) {',
    '    total += list[i];',
    '  }',
    '  return total;',
    '}',
  ], 2, '<= yerine < olmalı, yoksa liste dışına taşar.'),
  Puzzle('Sayı çift mi?', [
    'bool isEven(int n) {',
    '  return n % 2 == 1;',
    '}',
  ], 1, 'Çift sayıda kalan 0 olur: n % 2 == 0.', reward: 30),
  Puzzle('Listedeki en büyük sayıyı bul.', [
    'int maxOf(List<int> list) {',
    '  var best = list[0];',
    '  for (final x in list) {',
    '    if (x < best) best = x;',
    '  }',
    '  return best;',
    '}',
  ], 3, 'En büyüğü arıyoruz: x > best olmalı.'),
  Puzzle('18 yaş ve üstü giriş yapabilir.', [
    'bool canEnter(int age) {',
    '  if (age > 18) {',
    '    return true;',
    '  }',
    '  return false;',
    '}',
  ], 1, '18 yaş da girebilmeli: age >= 18.', reward: 40),
  Puzzle('Metni ters çevir.', [
    'String reverse(String s) {',
    '  var out = "";',
    '  for (var i = s.length; i >= 0; i--) {',
    '    out += s[i];',
    '  }',
    '  return out;',
    '}',
  ], 2, 'Son harfin indeksi s.length - 1.', reward: 60),
  Puzzle('Kaç tane pozitif sayı var?', [
    'int countPositive(List<int> list) {',
    '  var count = 0;',
    '  for (final x in list) {',
    '    if (x > 0) count = 1;',
    '  }',
    '  return count;',
    '}',
  ], 3, 'Sayaç artmalı: count++.'),
  Puzzle('a ile b\'nin yerini değiştir.', [
    'void swap(List<int> p) {',
    '  var a = p[0], b = p[1];',
    '  a = b;',
    '  b = a;',
    '  p[0] = a; p[1] = b;',
    '}',
  ], 2, 'Önce geçici değişkende sakla: final t = a; a = b; b = t;',
      reward: 70),
];
