import Flutter
import UIKit

/// Reprend le callback OAuth Google au niveau de la scène.
///
/// Avec UIScene, iOS ne rappelle plus `application(_:open:options:)`.
/// WebKit marque `scheme:/oauth2callback` comme URL invalide
/// (`requestURLIsValid = 0`) et annule la navigation : sans ce passage,
/// la feuille d'auth reste sur « Application not found ».
class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    for contexte in connectionOptions.urlContexts {
      klemiTransmettreUrlGoogle(contexte.url)
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    let restants = URLContexts.filter { !klemiTransmettreUrlGoogle($0.url) }
    if restants.isEmpty { return }
    super.scene(scene, openURLContexts: restants)
  }
}
