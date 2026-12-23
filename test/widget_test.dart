import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_centre/models.dart';

void main() {
  test('Âge calculé depuis la date de naissance', () {
    final i = Inscription.fromJson({
      'id': 'x',
      'created_at': '2026-12-13T09:00:00Z',
      'session': 'Décembre 2026',
      'enfant_nom': 'Test',
      'email': 'a@b.fr',
      'statut': 'valide',
      'data': {'enfant_naissance': '2017-03-14', 'part_seul': 'Non', 'pere_nom': 'Papa', 'personnes_autorisees': 'Tata – 06\nPapi'},
      'fichiers': {},
    });
    expect(i.age, isNotNull);
    expect(i.partSeul, isFalse);
    expect(i.personnesAutorisees, ['Papa', 'Tata – 06', 'Papi']);
  });

  test('Jours d\'une session', () {
    final s = SessionCentre.fromJson({'nom': 'S', 'debut': '2026-12-21', 'fin': '2026-12-27', 'tarif': 60});
    expect(s.jours.length, 7);
  });
}
