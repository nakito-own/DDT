import 'dart:js_interop';

import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

class MailHtmlRenderer extends StatefulWidget {
  const MailHtmlRenderer({super.key, required this.viewId, required this.html});

  final String viewId;
  final String html;

  @override
  State<MailHtmlRenderer> createState() => _MailHtmlRendererState();
}

class _MailHtmlRendererState extends State<MailHtmlRenderer> {
  static final Set<String> _registeredViews = <String>{};
  static final Map<String, String> _htmlByView = <String, String>{};
  static final Map<String, web.HTMLIFrameElement> _frames =
      <String, web.HTMLIFrameElement>{};
  static final Map<String, Object> _owners = <String, Object>{};

  final Object _owner = Object();

  @override
  void initState() {
    super.initState();
    _registerViewFactory();
    _publishHtml();
  }

  @override
  void didUpdateWidget(MailHtmlRenderer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewId != widget.viewId || oldWidget.html != widget.html) {
      _publishHtml();
    }
  }

  @override
  void dispose() {
    if (_owners[widget.viewId] == _owner) {
      _htmlByView[widget.viewId] = '';
      _frames[widget.viewId]?.srcdoc = ''.toJS;
    }
    super.dispose();
  }

  void _publishHtml() {
    _owners[widget.viewId] = _owner;
    _htmlByView[widget.viewId] = widget.html;
    _frames[widget.viewId]?.srcdoc = widget.html.toJS;
  }

  void _registerViewFactory() {
    final viewId = widget.viewId;
    if (_registeredViews.contains(viewId)) return;

    _registeredViews.add(viewId);
    ui_web.platformViewRegistry.registerViewFactory(viewId, (_) {
      final iframe = web.HTMLIFrameElement()
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.display = 'block'
        ..style.backgroundColor = '#ffffff'
        ..style.overflow = 'auto'
        ..referrerPolicy = 'no-referrer-when-downgrade'
        ..setAttribute('scrolling', 'yes')
        ..srcdoc = (_htmlByView[viewId] ?? '').toJS;
      _frames[viewId] = iframe;
      return iframe;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.white,
      child: HtmlElementView(viewType: widget.viewId),
    );
  }
}
