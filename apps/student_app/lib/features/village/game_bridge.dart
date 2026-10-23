class GameBridge {
  void Function(Map<String, dynamic>)? sender;
  void send(Map<String, dynamic> data) => sender?.call(data);
}

typedef GameMessage = void Function(Map<String, dynamic>);
