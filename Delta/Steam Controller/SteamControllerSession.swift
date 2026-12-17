//
//  SteamControllerSession.swift
//  Delta
//
//  Keeps the 2026 Steam Controller in gamepad mode and feeds DeltaCore.
//  Delta is by Riley Testut and the Delta contributors.
//  The Bluetooth driver is MIT-licensed SteamControllerKit. See SteamControllerKit/LICENSE.
//

import DeltaCore
import SteamControllerKit

/// Owns the Steam Controller driver for the life of the app.
///
/// The pad's default Bluetooth mode is a keyboard and mouse. The driver turns
/// that mode off and repeats the command every few seconds, so this object
/// stays alive from launch, including while a game is paused. A hidden
/// `GCVirtualController` is not used: it cannot represent a D-pad next to the
/// left stick, or Menu, View, and the Steam button.
final class SteamControllerSession
{
    static let shared = SteamControllerSession()
    
    /// Delta treats triggers as pressed or not. A light pull still counts.
    private static let triggerThreshold: Float = 0.30
    
    private static let digitalInputs: [MFiGameController.Input] = [
        .a, .b, .x, .y,
        .leftShoulder, .rightShoulder,
        .leftTrigger, .rightTrigger,
        .up, .down, .left, .right,
        .start, .select, .menu,
    ]
    
    private let center = SteamControllerCenter()
    private var pads: [UUID: SteamGameController] = [:]
    private var didConfigure = false
    
    private init() {}
    
    /// Starts Bluetooth listening. Safe to call again when the app returns to the foreground.
    func start()
    {
        if !self.didConfigure
        {
            self.didConfigure = true
            self.center.publishExtendedGamepad = false
            self.center.inputOptions = .standard
            self.center.onGamepadState = { [weak self] controller in
                self?.apply(controller)
            }
            self.center.onControllersChange = { [weak self] controllers in
                self?.sync(controllers)
            }
            self.center.onSystemKeyboardSuppressionChange = { [weak self] suppress in
                let padConnected = self?.pads.isEmpty == false
                ExternalGameControllerManager.shared.setIgnoresHardwareKeyboard(suppress || padConnected)
            }
        }
        
        self.center.start()
    }
    
    private func sync(_ controllers: [SteamController])
    {
        let live = Set(controllers.map(\.id))
        
        for identifier in self.pads.keys where !live.contains(identifier)
        {
            guard let pad = self.pads.removeValue(forKey: identifier) else { continue }
            
            // Release while the game is still listening, then tell Delta the pad left.
            pad.releaseAll()
            ExternalGameControllerManager.shared.unregister(pad)
        }
        
        // A connected pad is still a keyboard until lizard mode is off. Keep that keyboard
        // out of the player list before the pad itself is assigned an index.
        ExternalGameControllerManager.shared.setIgnoresHardwareKeyboard(!controllers.isEmpty)
        
        for controller in controllers
        {
            self.apply(controller)
        }
    }
    
    private func apply(_ controller: SteamController)
    {
        let pad = self.pad(for: controller)
        let state = controller.state
        let pressed = Self.digitalInputs(from: state)
        
        for input in Self.digitalInputs
        {
            pad.setDigital(input, pressed: pressed.contains(input))
        }
        
        // Sticks stay off the D-pad. Stick clicks have no MFi input, so they are ignored.
        pad.setLeftStick(x: state.leftStick.x, y: state.leftStick.y)
        pad.setRightStick(x: state.rightStick.x, y: state.rightStick.y)
    }
    
    private func pad(for controller: SteamController) -> SteamGameController
    {
        if let pad = self.pads[controller.id]
        {
            return pad
        }
        
        // Clear a lizard-mode keyboard before this pad takes a player index.
        ExternalGameControllerManager.shared.setIgnoresHardwareKeyboard(true)
        
        let pad = SteamGameController(identifier: controller.id, name: controller.name)
        self.pads[controller.id] = pad
        ExternalGameControllerManager.shared.register(pad)
        return pad
    }
    
    /// Positional face buttons, bumpers, digital triggers, D-pad, Menu as Start, View as Select, Steam as pause.
    private static func digitalInputs(from state: SteamGamepadState) -> Set<MFiGameController.Input>
    {
        var inputs = Set<MFiGameController.Input>()
        
        func hold(_ button: SteamGamepadButton, _ input: MFiGameController.Input)
        {
            if state.isPressed(button)
            {
                inputs.insert(input)
            }
        }
        
        // Bottom, right, left, top. The same positions as an Xbox pad.
        hold(.south, .a)
        hold(.east, .b)
        hold(.west, .x)
        hold(.north, .y)
        
        hold(.leftBumper, .leftShoulder)
        hold(.rightBumper, .rightShoulder)
        
        if state.leftTrigger >= self.triggerThreshold
        {
            inputs.insert(.leftTrigger)
        }
        if state.rightTrigger >= self.triggerThreshold
        {
            inputs.insert(.rightTrigger)
        }
        
        hold(.dpadUp, .up)
        hold(.dpadDown, .down)
        hold(.dpadLeft, .left)
        hold(.dpadRight, .right)
        
        // Menu (≡) is Start. View is Select. The Steam button is Delta's menu, which opens the pause menu on release.
        hold(.menu, .start)
        hold(.view, .select)
        hold(.guide, .menu)
        
        return inputs
    }
}
