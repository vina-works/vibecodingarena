/// Le chemin du lien d'invitation, et le paramètre qui porte le jeton.
const _path = '/invitation';
const _param = 'token';

/// 32 octets en base64url sans `=` : la forme exacte des jetons créés par la base.
final _token = RegExp(r'^[A-Za-z0-9_-]{43}$');

/// Vrai si [token] a la forme d'un jeton d'invitation.
bool isInvitationToken(String token) => _token.hasMatch(token);

/// Construit le lien d'invitation, le même que dans le QR code : `<base>/invitation?token=<jeton>`.
Uri invitationLink(Uri base, String token) => Uri(
  scheme: base.scheme,
  host: base.host,
  port: base.hasPort ? base.port : null,
  path: _path,
  queryParameters: {_param: token},
);

/// Le jeton d'invitation lu dans [uri], ou `null` si ce n'est pas un lien d'invitation valable.
/// L'hôte n'est pas vérifié : le même lien sert à l'app web et aux apps mobiles.
String? invitationTokenFrom(Uri uri) {
  if (uri.path != _path) return null;
  final tokens = uri.queryParametersAll[_param];
  if (tokens == null || tokens.length != 1) return null;
  return isInvitationToken(tokens.single) ? tokens.single : null;
}

/// La base du lien quand on ne peut pas faire mieux : le site de production.
const _defaultSite = 'https://vca.tenkko.fr';

/// La base du lien d'invitation. Sur le web, l'adresse de l'app ouverte ([current]) :
/// le lien ramène au même site. Ailleurs, [siteUrl] (`--dart-define=SITE_URL`), sinon le site de production.
Uri invitationLinkBase({required bool isWeb, required Uri current, required String siteUrl}) =>
    Uri.parse(isWeb ? current.origin : (siteUrl.isNotEmpty ? siteUrl : _defaultSite));
