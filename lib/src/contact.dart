import 'package:flutter/material.dart';

import 'package:tencent_cloud_chat_demo/src/contacts/contacts_page.dart';

class Contact extends StatelessWidget {
  final ValueChanged<String>? onTapItem;

  const Contact({Key? key, this.onTapItem}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ContactsPage(onTapItem: onTapItem);
  }
}
