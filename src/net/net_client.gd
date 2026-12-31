class_name NetClient
extends Node
## One WebSocket to a room. Text frames are JSON control messages; binary frames are car states.

signal opened
signal closed(reason: String)
signal message(data: Dictionary)
signal cars(slot: int, states: Array[CarState])

const PING_INTERVAL: float = 2.0
const PING: String = "p"
const PONG: String = "q"
const OPEN_TIMEOUT: float = 12.0
## The proxy in front of the server drops silent connections; losing several pings means gone.
const DEAD_AFTER: float = 15.0

## Half of the round trip to the server, in seconds.
var half_trip: float = 0.04

var _socket: WebSocketPeer
var _was_open: bool = false
var _waited: float = 0.0
var _ping_wait: float = 0.0
var _ping_sent: int = -1
var _heard: float = 0.0
var _refusal: String = ""


## Where rooms live: the site this page came from, or OVERIDE_SERVER for desktop builds and tests.
static func server_url() -> String:
	if OS.has_feature("web"):
		var page: JavaScriptObject = JavaScriptBridge.get_interface("overideOnline")
		return str(page.server()) if page != null else ""
	return OS.get_environment("OVERIDE_SERVER")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func open(path: String) -> void:
	close()
	var base: String = server_url()
	if base == "":
		closed.emit("Online play runs on the website version of the game.")
		return
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = 1 << 18
	_socket.max_queued_packets = 4096
	_was_open = false
	_waited = 0.0
	_heard = 0.0
	_ping_sent = -1
	_refusal = ""
	if _socket.connect_to_url(base + path) != OK:
		_socket = null
		closed.emit("Could not reach the server.")
		return
	set_process(true)


func is_open() -> bool:
	return _socket != null and _was_open


func close() -> void:
	set_process(false)
	_was_open = false
	if _socket != null:
		_socket.close(1000)
		_socket = null


func send(data: Dictionary) -> void:
	if is_open():
		_socket.send_text(JSON.stringify(data))


func send_cars(states: Array[CarState]) -> void:
	# Old positions are worthless, so a clogged connection skips instead of queueing.
	if is_open() and _socket.get_current_outbound_buffered_amount() < 8192:
		_socket.send(CarState.pack(states))


func _process(delta: float) -> void:
	_socket.poll()
	var state: WebSocketPeer.State = _socket.get_ready_state()
	if state == WebSocketPeer.STATE_CONNECTING:
		_waited += delta
		if _waited > OPEN_TIMEOUT:
			_lose("The server did not answer.")
		return
	if state == WebSocketPeer.STATE_OPEN and not _was_open:
		_was_open = true
		opened.emit()
	while _socket != null and _socket.get_available_packet_count() > 0:
		var packet: PackedByteArray = _socket.get_packet()
		_heard = 0.0
		_read(packet, _socket.was_string_packet())
	if _socket == null:
		return
	if state == WebSocketPeer.STATE_CLOSED:
		_lose(_refusal if _refusal != "" else ("Connection lost." if _was_open else "Could not reach the server."))
		return
	if state == WebSocketPeer.STATE_OPEN:
		# Loading a track can hold up a whole frame for seconds; that is not silence on the line.
		_heard += minf(delta, 1.0)
		_ping_wait -= delta
		if _ping_wait <= 0.0:
			_ping_wait = PING_INTERVAL
			_ping_sent = Time.get_ticks_msec()
			_socket.send_text(PING)
		if _heard > DEAD_AFTER:
			_lose("Connection lost.")


func _read(packet: PackedByteArray, is_text: bool) -> void:
	if not is_text:
		if packet.size() > 1:
			cars.emit(packet[0], CarState.unpack(packet.slice(1)))
		return
	var text: String = packet.get_string_from_utf8()
	if text == PONG:
		if _ping_sent >= 0:
			half_trip = lerpf(half_trip, clampf((Time.get_ticks_msec() - _ping_sent) / 2000.0, 0.0, 0.5), 0.4)
			_ping_sent = -1
		return
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		return
	if (data as Dictionary).get("t") == "refused":
		_refusal = str(data.get("text", ""))
		return
	message.emit(data)


func _lose(reason: String) -> void:
	close()
	closed.emit(reason)


func _exit_tree() -> void:
	close()
