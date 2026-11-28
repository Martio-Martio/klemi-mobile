import Flutter
import ObjectiveC
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let canal = FlutterMethodChannel(
      name: "klemi/config_google",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    canal.setMethodCallHandler { call, result in
      guard call.method == "lire" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(lireConfigGoogle())
    }
  }
}

/// Lit GIDClientID et les schémas d'URL sans appeler Google Sign-In.
/// Une NSException du SDK (config absente) n'est pas rattrapable côté Dart.
private func lireConfigGoogle() -> [String: Any] {
  let brut = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String ?? ""
  let clientId = brut.trimmingCharacters(in: .whitespacesAndNewlines)
  let serveurBrut = Bundle.main.object(forInfoDictionaryKey: "GIDServerClientID") as? String ?? ""
  let serverClientId = serveurBrut.trimmingCharacters(in: .whitespacesAndNewlines)
  var schemes: [String] = []
  if let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [Any] {
    for type in types {
      guard let dict = type as? [String: Any] else { continue }
      let liste = dict["CFBundleURLSchemes"] as? [Any] ?? []
      for scheme in liste {
        guard let valeur = scheme as? String else { continue }
        let propre = valeur.trimmingCharacters(in: .whitespacesAndNewlines)
        if !propre.isEmpty {
          schemes.append(propre)
        }
      }
    }
  }
  return [
    "gidClientId": clientId,
    "schemesUrl": schemes,
    "clientWebPresent": !serverClientId.isEmpty,
    "serverClientId": serverClientId,
  ]
}

/// Transmet l'URL de retour OAuth à GIDSignIn sans lier le module au target.
/// La classe est déjà dans le binaire (dépendance du plugin). `handle:` renvoie
/// un BOOL : on passe par l'IMP, pas par `perform` qui attend un objet.
@discardableResult
func klemiTransmettreUrlGoogle(_ url: URL) -> Bool {
  guard let classe = NSClassFromString("GIDSignIn") else { return false }
  let selecteurInstance = NSSelectorFromString("sharedInstance")
  guard let methodeClasse = class_getClassMethod(classe, selecteurInstance) else {
    return false
  }
  typealias SharedFn = @convention(c) (AnyClass, Selector) -> Unmanaged<AnyObject>
  let sharedFn = unsafeBitCast(
    method_getImplementation(methodeClasse),
    to: SharedFn.self,
  )
  let instance = sharedFn(classe, selecteurInstance).takeUnretainedValue()

  let selecteurUrl = NSSelectorFromString("handleURL:")
  guard let methode = class_getInstanceMethod(object_getClass(instance), selecteurUrl)
  else {
    return false
  }
  typealias HandleFn = @convention(c) (AnyObject, Selector, URL) -> Bool
  let handleFn = unsafeBitCast(method_getImplementation(methode), to: HandleFn.self)
  return handleFn(instance, selecteurUrl, url)
}
