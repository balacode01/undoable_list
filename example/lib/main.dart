import 'package:material_ui/material_ui.dart';
import 'package:undoable_list/undoable_list.dart';

void main() => runApp(const ExampleApp());

class Lead {
  const Lead(this.id, this.name, this.status);

  final int id;
  final String name;
  final String status;
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'undoable_list',
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.dark,
      ),
      home: const LeadsPage(),
    );
  }
}

class LeadsPage extends StatefulWidget {
  const LeadsPage({super.key});

  @override
  State<LeadsPage> createState() => _LeadsPageState();
}

class _LeadsPageState extends State<LeadsPage> {
  List<Lead> _leads = const [
    Lead(1, 'Priya Nair', 'Interested, call back'),
    Lead(2, 'Arun Kumar', 'New lead'),
    Lead(3, 'Meera Shah', 'Proposal sent'),
    Lead(4, 'Rahul Verma', 'Follow up Monday'),
    Lead(5, 'Divya Rao', 'Negotiation'),
  ];
  bool _serverFails = false;

  Future<void> _deleteOnServer(Lead lead) async {
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (_serverFails) throw Exception('The server is not available');
    if (!mounted) return;
    setState(() {
      _leads = [
        for (final other in _leads)
          if (other.id != lead.id) other,
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Leads')),
      body: Column(
        children: [
          SwitchListTile(
            title: const Text('Make the server fail'),
            value: _serverFails,
            onChanged: (value) => setState(() => _serverFails = value),
          ),
          const Divider(height: 1),
          Expanded(
            child: UndoableList<Lead>(
              items: _leads,
              idOf: (lead) => lead.id,
              onDelete: _deleteOnServer,
              style: UndoableListStyle(
                barColor: colors.inverseSurface,
                barTextColor: colors.onInverseSurface,
                undoColor: colors.inversePrimary,
                swipeColor: colors.error,
                swipeTextColor: colors.onError,
              ),
              onError: (failures) => debugPrint('${failures.first.error}'),
              itemBuilder: (context, lead, delete) => ListTile(
                title: Text(lead.name),
                subtitle: Text(lead.status),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Delete ${lead.name}',
                  onPressed: delete,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
