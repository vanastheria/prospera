extends Node
# Shared RPC surface. Server overrides behaviour; clients receive state only.
# Hidden gold deposits never leave the server: only survey hints are sent.
@rpc("any_peer", "reliable") func rpc_register(_name: String, _password: String) -> void: pass
@rpc("any_peer", "reliable") func rpc_login(_name: String, _password: String) -> void: pass
@rpc("any_peer", "reliable") func rpc_action(_action: String, _args: Dictionary) -> void: pass
@rpc("any_peer", "unreliable") func rpc_move(_x: float, _y: float) -> void: pass
@rpc("authority", "reliable") func rpc_state(_state: Dictionary) -> void: pass
@rpc("authority", "reliable") func rpc_result(_ok: bool, _msg: String, _data: Dictionary) -> void: pass
@rpc("authority", "unreliable") func rpc_positions(_pos: Dictionary) -> void: pass
