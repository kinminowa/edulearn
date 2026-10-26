/// Messages are local to the preview renderer; no game state is stored here.
class QuarterPreviewBridge {
  void Function(Map<String, dynamic>)? sender;
  void send(Map<String, dynamic> data) => sender?.call(data);
}

typedef QuarterPreviewMessage = void Function(Map<String, dynamic>);
