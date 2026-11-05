class SchoolClass {
  final String id;
  final String name;

  const SchoolClass({required this.id, required this.name});

  factory SchoolClass.fromJson(Map<String, dynamic> json) {
    return SchoolClass(
      id: json['id'].toString(),
      name: json['name']?.toString() ?? '',
    );
  }
}
