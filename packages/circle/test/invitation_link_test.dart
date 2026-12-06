import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/invitation_link.dart';

/// Un jeton comme la base en produit : 32 octets en base64url, sans `=`.
const _token = 'Ab9_-xYz0123456789abcdefghijklmnopqrstuvwxy';

void main() {
  test('le jeton fait 43 caractères', () => expect(_token.length, 43));

  test('aller-retour : le jeton se relit dans le lien construit', () {
    final link = invitationLink(Uri.parse('https://vca.tenkko.fr'), _token);
    expect(link.toString(), 'https://vca.tenkko.fr/invitation?token=$_token');
    expect(invitationTokenFrom(link), _token);
  });

  test('garde le port de la base et remplace son chemin', () {
    final link = invitationLink(Uri.parse('http://localhost:8080/app?x=1'), _token);
    expect(link.toString(), 'http://localhost:8080/invitation?token=$_token');
    expect(invitationTokenFrom(link), _token);
  });

  test("refuse un lien qui n'est pas un lien d'invitation", () {
    for (final link in [
      'https://vca.tenkko.fr/autre?token=$_token',
      'https://vca.tenkko.fr/invitation/x?token=$_token',
      'https://vca.tenkko.fr/invitation',
      'https://vca.tenkko.fr/invitation?jeton=$_token',
      'https://vca.tenkko.fr/invitation?token=$_token&token=$_token',
    ]) {
      expect(invitationTokenFrom(Uri.parse(link)), isNull, reason: link);
    }
  });

  test('refuse un jeton de mauvaise longueur ou hors base64url', () {
    for (final token in [
      _token.substring(1),
      '${_token}A',
      '${_token.substring(1)}=',
      '${_token.substring(1)}+',
      '${_token.substring(1)}/',
      '${_token.substring(1)}.',
      '',
    ]) {
      final link = Uri.parse('https://vca.tenkko.fr/invitation?token=${Uri.encodeQueryComponent(token)}');
      expect(invitationTokenFrom(link), isNull, reason: token);
    }
  });

  test("la base du lien : le site web ouvert, sinon SITE_URL, sinon le site de production", () {
    final web = Uri.parse('http://localhost:8080/app?x=1');
    expect(invitationLinkBase(isWeb: true, current: web, siteUrl: 'https://autre.fr'), Uri.parse('http://localhost:8080'));
    expect(invitationLinkBase(isWeb: false, current: web, siteUrl: 'https://autre.fr'), Uri.parse('https://autre.fr'));
    expect(invitationLinkBase(isWeb: false, current: web, siteUrl: ''), Uri.parse('https://vca.tenkko.fr'));
  });
}
