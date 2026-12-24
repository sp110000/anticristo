// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $ConversationsTable extends Conversations
    with TableInfo<$ConversationsTable, ConversationEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ConversationsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
      'title', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _messageCountMeta =
      const VerificationMeta('messageCount');
  @override
  late final GeneratedColumn<int> messageCount = GeneratedColumn<int>(
      'message_count', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _cuadernoIdMeta =
      const VerificationMeta('cuadernoId');
  @override
  late final GeneratedColumn<String> cuadernoId = GeneratedColumn<String>(
      'cuaderno_id', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  @override
  List<GeneratedColumn> get $columns =>
      [id, title, createdAt, updatedAt, messageCount, cuadernoId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'conversations';
  @override
  VerificationContext validateIntegrity(Insertable<ConversationEntry> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
          _titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('message_count')) {
      context.handle(
          _messageCountMeta,
          messageCount.isAcceptableOrUnknown(
              data['message_count']!, _messageCountMeta));
    }
    if (data.containsKey('cuaderno_id')) {
      context.handle(
          _cuadernoIdMeta,
          cuadernoId.isAcceptableOrUnknown(
              data['cuaderno_id']!, _cuadernoIdMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ConversationEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ConversationEntry(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      title: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
      messageCount: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}message_count'])!,
      cuadernoId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}cuaderno_id']),
    );
  }

  @override
  $ConversationsTable createAlias(String alias) {
    return $ConversationsTable(attachedDatabase, alias);
  }
}

class ConversationEntry extends DataClass
    implements Insertable<ConversationEntry> {
  final String id;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int messageCount;

  /// Cuaderno en el que se trabaja (v3). `null` = todas las fuentes.
  final String? cuadernoId;
  const ConversationEntry(
      {required this.id,
      required this.title,
      required this.createdAt,
      required this.updatedAt,
      required this.messageCount,
      this.cuadernoId});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    map['message_count'] = Variable<int>(messageCount);
    if (!nullToAbsent || cuadernoId != null) {
      map['cuaderno_id'] = Variable<String>(cuadernoId);
    }
    return map;
  }

  ConversationsCompanion toCompanion(bool nullToAbsent) {
    return ConversationsCompanion(
      id: Value(id),
      title: Value(title),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      messageCount: Value(messageCount),
      cuadernoId: cuadernoId == null && nullToAbsent
          ? const Value.absent()
          : Value(cuadernoId),
    );
  }

  factory ConversationEntry.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ConversationEntry(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      messageCount: serializer.fromJson<int>(json['messageCount']),
      cuadernoId: serializer.fromJson<String?>(json['cuadernoId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'messageCount': serializer.toJson<int>(messageCount),
      'cuadernoId': serializer.toJson<String?>(cuadernoId),
    };
  }

  ConversationEntry copyWith(
          {String? id,
          String? title,
          DateTime? createdAt,
          DateTime? updatedAt,
          int? messageCount,
          Value<String?> cuadernoId = const Value.absent()}) =>
      ConversationEntry(
        id: id ?? this.id,
        title: title ?? this.title,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        messageCount: messageCount ?? this.messageCount,
        cuadernoId: cuadernoId.present ? cuadernoId.value : this.cuadernoId,
      );
  ConversationEntry copyWithCompanion(ConversationsCompanion data) {
    return ConversationEntry(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      messageCount: data.messageCount.present
          ? data.messageCount.value
          : this.messageCount,
      cuadernoId:
          data.cuadernoId.present ? data.cuadernoId.value : this.cuadernoId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ConversationEntry(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('messageCount: $messageCount, ')
          ..write('cuadernoId: $cuadernoId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, title, createdAt, updatedAt, messageCount, cuadernoId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ConversationEntry &&
          other.id == this.id &&
          other.title == this.title &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.messageCount == this.messageCount &&
          other.cuadernoId == this.cuadernoId);
}

class ConversationsCompanion extends UpdateCompanion<ConversationEntry> {
  final Value<String> id;
  final Value<String> title;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> messageCount;
  final Value<String?> cuadernoId;
  final Value<int> rowid;
  const ConversationsCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.messageCount = const Value.absent(),
    this.cuadernoId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ConversationsCompanion.insert({
    required String id,
    required String title,
    required DateTime createdAt,
    required DateTime updatedAt,
    this.messageCount = const Value.absent(),
    this.cuadernoId = const Value.absent(),
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        title = Value(title),
        createdAt = Value(createdAt),
        updatedAt = Value(updatedAt);
  static Insertable<ConversationEntry> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? messageCount,
    Expression<String>? cuadernoId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (messageCount != null) 'message_count': messageCount,
      if (cuadernoId != null) 'cuaderno_id': cuadernoId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ConversationsCompanion copyWith(
      {Value<String>? id,
      Value<String>? title,
      Value<DateTime>? createdAt,
      Value<DateTime>? updatedAt,
      Value<int>? messageCount,
      Value<String?>? cuadernoId,
      Value<int>? rowid}) {
    return ConversationsCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      messageCount: messageCount ?? this.messageCount,
      cuadernoId: cuadernoId ?? this.cuadernoId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (messageCount.present) {
      map['message_count'] = Variable<int>(messageCount.value);
    }
    if (cuadernoId.present) {
      map['cuaderno_id'] = Variable<String>(cuadernoId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ConversationsCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('messageCount: $messageCount, ')
          ..write('cuadernoId: $cuadernoId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MessagesTable extends Messages
    with TableInfo<$MessagesTable, MessageEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MessagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _conversationIdMeta =
      const VerificationMeta('conversationId');
  @override
  late final GeneratedColumn<String> conversationId = GeneratedColumn<String>(
      'conversation_id', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: true,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('REFERENCES conversations (id)'));
  static const VerificationMeta _roleMeta = const VerificationMeta('role');
  @override
  late final GeneratedColumn<String> role = GeneratedColumn<String>(
      'role', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _contentMeta =
      const VerificationMeta('content');
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
      'content', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _timestampMeta =
      const VerificationMeta('timestamp');
  @override
  late final GeneratedColumn<DateTime> timestamp = GeneratedColumn<DateTime>(
      'timestamp', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _sourcesMeta =
      const VerificationMeta('sources');
  @override
  late final GeneratedColumn<String> sources = GeneratedColumn<String>(
      'sources', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  @override
  List<GeneratedColumn> get $columns =>
      [id, conversationId, role, content, timestamp, sources];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'messages';
  @override
  VerificationContext validateIntegrity(Insertable<MessageEntry> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('conversation_id')) {
      context.handle(
          _conversationIdMeta,
          conversationId.isAcceptableOrUnknown(
              data['conversation_id']!, _conversationIdMeta));
    } else if (isInserting) {
      context.missing(_conversationIdMeta);
    }
    if (data.containsKey('role')) {
      context.handle(
          _roleMeta, role.isAcceptableOrUnknown(data['role']!, _roleMeta));
    } else if (isInserting) {
      context.missing(_roleMeta);
    }
    if (data.containsKey('content')) {
      context.handle(_contentMeta,
          content.isAcceptableOrUnknown(data['content']!, _contentMeta));
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('timestamp')) {
      context.handle(_timestampMeta,
          timestamp.isAcceptableOrUnknown(data['timestamp']!, _timestampMeta));
    } else if (isInserting) {
      context.missing(_timestampMeta);
    }
    if (data.containsKey('sources')) {
      context.handle(_sourcesMeta,
          sources.isAcceptableOrUnknown(data['sources']!, _sourcesMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MessageEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MessageEntry(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      conversationId: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}conversation_id'])!,
      role: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}role'])!,
      content: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}content'])!,
      timestamp: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}timestamp'])!,
      sources: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}sources']),
    );
  }

  @override
  $MessagesTable createAlias(String alias) {
    return $MessagesTable(attachedDatabase, alias);
  }
}

class MessageEntry extends DataClass implements Insertable<MessageEntry> {
  final String id;
  final String conversationId;
  final String role;
  final String content;
  final DateTime timestamp;
  final String? sources;
  const MessageEntry(
      {required this.id,
      required this.conversationId,
      required this.role,
      required this.content,
      required this.timestamp,
      this.sources});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['conversation_id'] = Variable<String>(conversationId);
    map['role'] = Variable<String>(role);
    map['content'] = Variable<String>(content);
    map['timestamp'] = Variable<DateTime>(timestamp);
    if (!nullToAbsent || sources != null) {
      map['sources'] = Variable<String>(sources);
    }
    return map;
  }

  MessagesCompanion toCompanion(bool nullToAbsent) {
    return MessagesCompanion(
      id: Value(id),
      conversationId: Value(conversationId),
      role: Value(role),
      content: Value(content),
      timestamp: Value(timestamp),
      sources: sources == null && nullToAbsent
          ? const Value.absent()
          : Value(sources),
    );
  }

  factory MessageEntry.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MessageEntry(
      id: serializer.fromJson<String>(json['id']),
      conversationId: serializer.fromJson<String>(json['conversationId']),
      role: serializer.fromJson<String>(json['role']),
      content: serializer.fromJson<String>(json['content']),
      timestamp: serializer.fromJson<DateTime>(json['timestamp']),
      sources: serializer.fromJson<String?>(json['sources']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'conversationId': serializer.toJson<String>(conversationId),
      'role': serializer.toJson<String>(role),
      'content': serializer.toJson<String>(content),
      'timestamp': serializer.toJson<DateTime>(timestamp),
      'sources': serializer.toJson<String?>(sources),
    };
  }

  MessageEntry copyWith(
          {String? id,
          String? conversationId,
          String? role,
          String? content,
          DateTime? timestamp,
          Value<String?> sources = const Value.absent()}) =>
      MessageEntry(
        id: id ?? this.id,
        conversationId: conversationId ?? this.conversationId,
        role: role ?? this.role,
        content: content ?? this.content,
        timestamp: timestamp ?? this.timestamp,
        sources: sources.present ? sources.value : this.sources,
      );
  MessageEntry copyWithCompanion(MessagesCompanion data) {
    return MessageEntry(
      id: data.id.present ? data.id.value : this.id,
      conversationId: data.conversationId.present
          ? data.conversationId.value
          : this.conversationId,
      role: data.role.present ? data.role.value : this.role,
      content: data.content.present ? data.content.value : this.content,
      timestamp: data.timestamp.present ? data.timestamp.value : this.timestamp,
      sources: data.sources.present ? data.sources.value : this.sources,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MessageEntry(')
          ..write('id: $id, ')
          ..write('conversationId: $conversationId, ')
          ..write('role: $role, ')
          ..write('content: $content, ')
          ..write('timestamp: $timestamp, ')
          ..write('sources: $sources')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, conversationId, role, content, timestamp, sources);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MessageEntry &&
          other.id == this.id &&
          other.conversationId == this.conversationId &&
          other.role == this.role &&
          other.content == this.content &&
          other.timestamp == this.timestamp &&
          other.sources == this.sources);
}

class MessagesCompanion extends UpdateCompanion<MessageEntry> {
  final Value<String> id;
  final Value<String> conversationId;
  final Value<String> role;
  final Value<String> content;
  final Value<DateTime> timestamp;
  final Value<String?> sources;
  final Value<int> rowid;
  const MessagesCompanion({
    this.id = const Value.absent(),
    this.conversationId = const Value.absent(),
    this.role = const Value.absent(),
    this.content = const Value.absent(),
    this.timestamp = const Value.absent(),
    this.sources = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MessagesCompanion.insert({
    required String id,
    required String conversationId,
    required String role,
    required String content,
    required DateTime timestamp,
    this.sources = const Value.absent(),
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        conversationId = Value(conversationId),
        role = Value(role),
        content = Value(content),
        timestamp = Value(timestamp);
  static Insertable<MessageEntry> custom({
    Expression<String>? id,
    Expression<String>? conversationId,
    Expression<String>? role,
    Expression<String>? content,
    Expression<DateTime>? timestamp,
    Expression<String>? sources,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (conversationId != null) 'conversation_id': conversationId,
      if (role != null) 'role': role,
      if (content != null) 'content': content,
      if (timestamp != null) 'timestamp': timestamp,
      if (sources != null) 'sources': sources,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MessagesCompanion copyWith(
      {Value<String>? id,
      Value<String>? conversationId,
      Value<String>? role,
      Value<String>? content,
      Value<DateTime>? timestamp,
      Value<String?>? sources,
      Value<int>? rowid}) {
    return MessagesCompanion(
      id: id ?? this.id,
      conversationId: conversationId ?? this.conversationId,
      role: role ?? this.role,
      content: content ?? this.content,
      timestamp: timestamp ?? this.timestamp,
      sources: sources ?? this.sources,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (conversationId.present) {
      map['conversation_id'] = Variable<String>(conversationId.value);
    }
    if (role.present) {
      map['role'] = Variable<String>(role.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (timestamp.present) {
      map['timestamp'] = Variable<DateTime>(timestamp.value);
    }
    if (sources.present) {
      map['sources'] = Variable<String>(sources.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MessagesCompanion(')
          ..write('id: $id, ')
          ..write('conversationId: $conversationId, ')
          ..write('role: $role, ')
          ..write('content: $content, ')
          ..write('timestamp: $timestamp, ')
          ..write('sources: $sources, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DocumentsTable extends Documents
    with TableInfo<$DocumentsTable, DocumentEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DocumentsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
      'name', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _pathMeta = const VerificationMeta('path');
  @override
  late final GeneratedColumn<String> path = GeneratedColumn<String>(
      'path', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _chunkCountMeta =
      const VerificationMeta('chunkCount');
  @override
  late final GeneratedColumn<int> chunkCount = GeneratedColumn<int>(
      'chunk_count', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _addedAtMeta =
      const VerificationMeta('addedAt');
  @override
  late final GeneratedColumn<DateTime> addedAt = GeneratedColumn<DateTime>(
      'added_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _sizeKbMeta = const VerificationMeta('sizeKb');
  @override
  late final GeneratedColumn<int> sizeKb = GeneratedColumn<int>(
      'size_kb', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _resumenMeta =
      const VerificationMeta('resumen');
  @override
  late final GeneratedColumn<String> resumen = GeneratedColumn<String>(
      'resumen', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  @override
  List<GeneratedColumn> get $columns =>
      [id, name, path, chunkCount, addedAt, sizeKb, resumen];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'documents';
  @override
  VerificationContext validateIntegrity(Insertable<DocumentEntry> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
          _nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('path')) {
      context.handle(
          _pathMeta, path.isAcceptableOrUnknown(data['path']!, _pathMeta));
    } else if (isInserting) {
      context.missing(_pathMeta);
    }
    if (data.containsKey('chunk_count')) {
      context.handle(
          _chunkCountMeta,
          chunkCount.isAcceptableOrUnknown(
              data['chunk_count']!, _chunkCountMeta));
    }
    if (data.containsKey('added_at')) {
      context.handle(_addedAtMeta,
          addedAt.isAcceptableOrUnknown(data['added_at']!, _addedAtMeta));
    } else if (isInserting) {
      context.missing(_addedAtMeta);
    }
    if (data.containsKey('size_kb')) {
      context.handle(_sizeKbMeta,
          sizeKb.isAcceptableOrUnknown(data['size_kb']!, _sizeKbMeta));
    }
    if (data.containsKey('resumen')) {
      context.handle(_resumenMeta,
          resumen.isAcceptableOrUnknown(data['resumen']!, _resumenMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DocumentEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DocumentEntry(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      name: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      path: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}path'])!,
      chunkCount: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}chunk_count'])!,
      addedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}added_at'])!,
      sizeKb: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}size_kb'])!,
      resumen: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}resumen']),
    );
  }

  @override
  $DocumentsTable createAlias(String alias) {
    return $DocumentsTable(attachedDatabase, alias);
  }
}

class DocumentEntry extends DataClass implements Insertable<DocumentEntry> {
  final String id;
  final String name;
  final String path;
  final int chunkCount;
  final DateTime addedAt;
  final int sizeKb;

  /// Resumen generado por el modelo a petición de la persona (v3).
  final String? resumen;
  const DocumentEntry(
      {required this.id,
      required this.name,
      required this.path,
      required this.chunkCount,
      required this.addedAt,
      required this.sizeKb,
      this.resumen});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['path'] = Variable<String>(path);
    map['chunk_count'] = Variable<int>(chunkCount);
    map['added_at'] = Variable<DateTime>(addedAt);
    map['size_kb'] = Variable<int>(sizeKb);
    if (!nullToAbsent || resumen != null) {
      map['resumen'] = Variable<String>(resumen);
    }
    return map;
  }

  DocumentsCompanion toCompanion(bool nullToAbsent) {
    return DocumentsCompanion(
      id: Value(id),
      name: Value(name),
      path: Value(path),
      chunkCount: Value(chunkCount),
      addedAt: Value(addedAt),
      sizeKb: Value(sizeKb),
      resumen: resumen == null && nullToAbsent
          ? const Value.absent()
          : Value(resumen),
    );
  }

  factory DocumentEntry.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DocumentEntry(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      path: serializer.fromJson<String>(json['path']),
      chunkCount: serializer.fromJson<int>(json['chunkCount']),
      addedAt: serializer.fromJson<DateTime>(json['addedAt']),
      sizeKb: serializer.fromJson<int>(json['sizeKb']),
      resumen: serializer.fromJson<String?>(json['resumen']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'path': serializer.toJson<String>(path),
      'chunkCount': serializer.toJson<int>(chunkCount),
      'addedAt': serializer.toJson<DateTime>(addedAt),
      'sizeKb': serializer.toJson<int>(sizeKb),
      'resumen': serializer.toJson<String?>(resumen),
    };
  }

  DocumentEntry copyWith(
          {String? id,
          String? name,
          String? path,
          int? chunkCount,
          DateTime? addedAt,
          int? sizeKb,
          Value<String?> resumen = const Value.absent()}) =>
      DocumentEntry(
        id: id ?? this.id,
        name: name ?? this.name,
        path: path ?? this.path,
        chunkCount: chunkCount ?? this.chunkCount,
        addedAt: addedAt ?? this.addedAt,
        sizeKb: sizeKb ?? this.sizeKb,
        resumen: resumen.present ? resumen.value : this.resumen,
      );
  DocumentEntry copyWithCompanion(DocumentsCompanion data) {
    return DocumentEntry(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      path: data.path.present ? data.path.value : this.path,
      chunkCount:
          data.chunkCount.present ? data.chunkCount.value : this.chunkCount,
      addedAt: data.addedAt.present ? data.addedAt.value : this.addedAt,
      sizeKb: data.sizeKb.present ? data.sizeKb.value : this.sizeKb,
      resumen: data.resumen.present ? data.resumen.value : this.resumen,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DocumentEntry(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('path: $path, ')
          ..write('chunkCount: $chunkCount, ')
          ..write('addedAt: $addedAt, ')
          ..write('sizeKb: $sizeKb, ')
          ..write('resumen: $resumen')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, name, path, chunkCount, addedAt, sizeKb, resumen);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DocumentEntry &&
          other.id == this.id &&
          other.name == this.name &&
          other.path == this.path &&
          other.chunkCount == this.chunkCount &&
          other.addedAt == this.addedAt &&
          other.sizeKb == this.sizeKb &&
          other.resumen == this.resumen);
}

class DocumentsCompanion extends UpdateCompanion<DocumentEntry> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> path;
  final Value<int> chunkCount;
  final Value<DateTime> addedAt;
  final Value<int> sizeKb;
  final Value<String?> resumen;
  final Value<int> rowid;
  const DocumentsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.path = const Value.absent(),
    this.chunkCount = const Value.absent(),
    this.addedAt = const Value.absent(),
    this.sizeKb = const Value.absent(),
    this.resumen = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DocumentsCompanion.insert({
    required String id,
    required String name,
    required String path,
    this.chunkCount = const Value.absent(),
    required DateTime addedAt,
    this.sizeKb = const Value.absent(),
    this.resumen = const Value.absent(),
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        name = Value(name),
        path = Value(path),
        addedAt = Value(addedAt);
  static Insertable<DocumentEntry> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? path,
    Expression<int>? chunkCount,
    Expression<DateTime>? addedAt,
    Expression<int>? sizeKb,
    Expression<String>? resumen,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (path != null) 'path': path,
      if (chunkCount != null) 'chunk_count': chunkCount,
      if (addedAt != null) 'added_at': addedAt,
      if (sizeKb != null) 'size_kb': sizeKb,
      if (resumen != null) 'resumen': resumen,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DocumentsCompanion copyWith(
      {Value<String>? id,
      Value<String>? name,
      Value<String>? path,
      Value<int>? chunkCount,
      Value<DateTime>? addedAt,
      Value<int>? sizeKb,
      Value<String?>? resumen,
      Value<int>? rowid}) {
    return DocumentsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      path: path ?? this.path,
      chunkCount: chunkCount ?? this.chunkCount,
      addedAt: addedAt ?? this.addedAt,
      sizeKb: sizeKb ?? this.sizeKb,
      resumen: resumen ?? this.resumen,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (path.present) {
      map['path'] = Variable<String>(path.value);
    }
    if (chunkCount.present) {
      map['chunk_count'] = Variable<int>(chunkCount.value);
    }
    if (addedAt.present) {
      map['added_at'] = Variable<DateTime>(addedAt.value);
    }
    if (sizeKb.present) {
      map['size_kb'] = Variable<int>(sizeKb.value);
    }
    if (resumen.present) {
      map['resumen'] = Variable<String>(resumen.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DocumentsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('path: $path, ')
          ..write('chunkCount: $chunkCount, ')
          ..write('addedAt: $addedAt, ')
          ..write('sizeKb: $sizeKb, ')
          ..write('resumen: $resumen, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $KnowledgeChunksTable extends KnowledgeChunks
    with TableInfo<$KnowledgeChunksTable, KnowledgeChunkEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $KnowledgeChunksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _documentIdMeta =
      const VerificationMeta('documentId');
  @override
  late final GeneratedColumn<String> documentId = GeneratedColumn<String>(
      'document_id', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: true,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('REFERENCES documents (id)'));
  static const VerificationMeta _documentNameMeta =
      const VerificationMeta('documentName');
  @override
  late final GeneratedColumn<String> documentName = GeneratedColumn<String>(
      'document_name', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _contentMeta =
      const VerificationMeta('content');
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
      'content', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _chunkIndexMeta =
      const VerificationMeta('chunkIndex');
  @override
  late final GeneratedColumn<int> chunkIndex = GeneratedColumn<int>(
      'chunk_index', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _embeddingMeta =
      const VerificationMeta('embedding');
  @override
  late final GeneratedColumn<String> embedding = GeneratedColumn<String>(
      'embedding', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _categoriaMeta =
      const VerificationMeta('categoria');
  @override
  late final GeneratedColumn<String> categoria = GeneratedColumn<String>(
      'categoria', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _metadataMeta =
      const VerificationMeta('metadata');
  @override
  late final GeneratedColumn<String> metadata = GeneratedColumn<String>(
      'metadata', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _searchTextMeta =
      const VerificationMeta('searchText');
  @override
  late final GeneratedColumn<String> searchText = GeneratedColumn<String>(
      'search_text', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  @override
  List<GeneratedColumn> get $columns => [
        id,
        documentId,
        documentName,
        content,
        chunkIndex,
        embedding,
        categoria,
        metadata,
        searchText
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'knowledge_chunks';
  @override
  VerificationContext validateIntegrity(
      Insertable<KnowledgeChunkEntry> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('document_id')) {
      context.handle(
          _documentIdMeta,
          documentId.isAcceptableOrUnknown(
              data['document_id']!, _documentIdMeta));
    } else if (isInserting) {
      context.missing(_documentIdMeta);
    }
    if (data.containsKey('document_name')) {
      context.handle(
          _documentNameMeta,
          documentName.isAcceptableOrUnknown(
              data['document_name']!, _documentNameMeta));
    } else if (isInserting) {
      context.missing(_documentNameMeta);
    }
    if (data.containsKey('content')) {
      context.handle(_contentMeta,
          content.isAcceptableOrUnknown(data['content']!, _contentMeta));
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('chunk_index')) {
      context.handle(
          _chunkIndexMeta,
          chunkIndex.isAcceptableOrUnknown(
              data['chunk_index']!, _chunkIndexMeta));
    } else if (isInserting) {
      context.missing(_chunkIndexMeta);
    }
    if (data.containsKey('embedding')) {
      context.handle(_embeddingMeta,
          embedding.isAcceptableOrUnknown(data['embedding']!, _embeddingMeta));
    } else if (isInserting) {
      context.missing(_embeddingMeta);
    }
    if (data.containsKey('categoria')) {
      context.handle(_categoriaMeta,
          categoria.isAcceptableOrUnknown(data['categoria']!, _categoriaMeta));
    }
    if (data.containsKey('metadata')) {
      context.handle(_metadataMeta,
          metadata.isAcceptableOrUnknown(data['metadata']!, _metadataMeta));
    }
    if (data.containsKey('search_text')) {
      context.handle(
          _searchTextMeta,
          searchText.isAcceptableOrUnknown(
              data['search_text']!, _searchTextMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  KnowledgeChunkEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return KnowledgeChunkEntry(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      documentId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}document_id'])!,
      documentName: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}document_name'])!,
      content: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}content'])!,
      chunkIndex: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}chunk_index'])!,
      embedding: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}embedding'])!,
      categoria: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}categoria']),
      metadata: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}metadata']),
      searchText: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}search_text'])!,
    );
  }

  @override
  $KnowledgeChunksTable createAlias(String alias) {
    return $KnowledgeChunksTable(attachedDatabase, alias);
  }
}

class KnowledgeChunkEntry extends DataClass
    implements Insertable<KnowledgeChunkEntry> {
  final String id;
  final String documentId;
  final String documentName;
  final String content;
  final int chunkIndex;
  final String embedding;
  final String? categoria;
  final String? metadata;

  /// Lo que indexa FTS5 (v3): palabras sin tildes y sus claves, con el nombre
  /// del documento y los títulos por encima (`textoDeBusqueda`).
  final String searchText;
  const KnowledgeChunkEntry(
      {required this.id,
      required this.documentId,
      required this.documentName,
      required this.content,
      required this.chunkIndex,
      required this.embedding,
      this.categoria,
      this.metadata,
      required this.searchText});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['document_id'] = Variable<String>(documentId);
    map['document_name'] = Variable<String>(documentName);
    map['content'] = Variable<String>(content);
    map['chunk_index'] = Variable<int>(chunkIndex);
    map['embedding'] = Variable<String>(embedding);
    if (!nullToAbsent || categoria != null) {
      map['categoria'] = Variable<String>(categoria);
    }
    if (!nullToAbsent || metadata != null) {
      map['metadata'] = Variable<String>(metadata);
    }
    map['search_text'] = Variable<String>(searchText);
    return map;
  }

  KnowledgeChunksCompanion toCompanion(bool nullToAbsent) {
    return KnowledgeChunksCompanion(
      id: Value(id),
      documentId: Value(documentId),
      documentName: Value(documentName),
      content: Value(content),
      chunkIndex: Value(chunkIndex),
      embedding: Value(embedding),
      categoria: categoria == null && nullToAbsent
          ? const Value.absent()
          : Value(categoria),
      metadata: metadata == null && nullToAbsent
          ? const Value.absent()
          : Value(metadata),
      searchText: Value(searchText),
    );
  }

  factory KnowledgeChunkEntry.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return KnowledgeChunkEntry(
      id: serializer.fromJson<String>(json['id']),
      documentId: serializer.fromJson<String>(json['documentId']),
      documentName: serializer.fromJson<String>(json['documentName']),
      content: serializer.fromJson<String>(json['content']),
      chunkIndex: serializer.fromJson<int>(json['chunkIndex']),
      embedding: serializer.fromJson<String>(json['embedding']),
      categoria: serializer.fromJson<String?>(json['categoria']),
      metadata: serializer.fromJson<String?>(json['metadata']),
      searchText: serializer.fromJson<String>(json['searchText']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'documentId': serializer.toJson<String>(documentId),
      'documentName': serializer.toJson<String>(documentName),
      'content': serializer.toJson<String>(content),
      'chunkIndex': serializer.toJson<int>(chunkIndex),
      'embedding': serializer.toJson<String>(embedding),
      'categoria': serializer.toJson<String?>(categoria),
      'metadata': serializer.toJson<String?>(metadata),
      'searchText': serializer.toJson<String>(searchText),
    };
  }

  KnowledgeChunkEntry copyWith(
          {String? id,
          String? documentId,
          String? documentName,
          String? content,
          int? chunkIndex,
          String? embedding,
          Value<String?> categoria = const Value.absent(),
          Value<String?> metadata = const Value.absent(),
          String? searchText}) =>
      KnowledgeChunkEntry(
        id: id ?? this.id,
        documentId: documentId ?? this.documentId,
        documentName: documentName ?? this.documentName,
        content: content ?? this.content,
        chunkIndex: chunkIndex ?? this.chunkIndex,
        embedding: embedding ?? this.embedding,
        categoria: categoria.present ? categoria.value : this.categoria,
        metadata: metadata.present ? metadata.value : this.metadata,
        searchText: searchText ?? this.searchText,
      );
  KnowledgeChunkEntry copyWithCompanion(KnowledgeChunksCompanion data) {
    return KnowledgeChunkEntry(
      id: data.id.present ? data.id.value : this.id,
      documentId:
          data.documentId.present ? data.documentId.value : this.documentId,
      documentName: data.documentName.present
          ? data.documentName.value
          : this.documentName,
      content: data.content.present ? data.content.value : this.content,
      chunkIndex:
          data.chunkIndex.present ? data.chunkIndex.value : this.chunkIndex,
      embedding: data.embedding.present ? data.embedding.value : this.embedding,
      categoria: data.categoria.present ? data.categoria.value : this.categoria,
      metadata: data.metadata.present ? data.metadata.value : this.metadata,
      searchText:
          data.searchText.present ? data.searchText.value : this.searchText,
    );
  }

  @override
  String toString() {
    return (StringBuffer('KnowledgeChunkEntry(')
          ..write('id: $id, ')
          ..write('documentId: $documentId, ')
          ..write('documentName: $documentName, ')
          ..write('content: $content, ')
          ..write('chunkIndex: $chunkIndex, ')
          ..write('embedding: $embedding, ')
          ..write('categoria: $categoria, ')
          ..write('metadata: $metadata, ')
          ..write('searchText: $searchText')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, documentId, documentName, content,
      chunkIndex, embedding, categoria, metadata, searchText);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is KnowledgeChunkEntry &&
          other.id == this.id &&
          other.documentId == this.documentId &&
          other.documentName == this.documentName &&
          other.content == this.content &&
          other.chunkIndex == this.chunkIndex &&
          other.embedding == this.embedding &&
          other.categoria == this.categoria &&
          other.metadata == this.metadata &&
          other.searchText == this.searchText);
}

class KnowledgeChunksCompanion extends UpdateCompanion<KnowledgeChunkEntry> {
  final Value<String> id;
  final Value<String> documentId;
  final Value<String> documentName;
  final Value<String> content;
  final Value<int> chunkIndex;
  final Value<String> embedding;
  final Value<String?> categoria;
  final Value<String?> metadata;
  final Value<String> searchText;
  final Value<int> rowid;
  const KnowledgeChunksCompanion({
    this.id = const Value.absent(),
    this.documentId = const Value.absent(),
    this.documentName = const Value.absent(),
    this.content = const Value.absent(),
    this.chunkIndex = const Value.absent(),
    this.embedding = const Value.absent(),
    this.categoria = const Value.absent(),
    this.metadata = const Value.absent(),
    this.searchText = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  KnowledgeChunksCompanion.insert({
    required String id,
    required String documentId,
    required String documentName,
    required String content,
    required int chunkIndex,
    required String embedding,
    this.categoria = const Value.absent(),
    this.metadata = const Value.absent(),
    this.searchText = const Value.absent(),
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        documentId = Value(documentId),
        documentName = Value(documentName),
        content = Value(content),
        chunkIndex = Value(chunkIndex),
        embedding = Value(embedding);
  static Insertable<KnowledgeChunkEntry> custom({
    Expression<String>? id,
    Expression<String>? documentId,
    Expression<String>? documentName,
    Expression<String>? content,
    Expression<int>? chunkIndex,
    Expression<String>? embedding,
    Expression<String>? categoria,
    Expression<String>? metadata,
    Expression<String>? searchText,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (documentId != null) 'document_id': documentId,
      if (documentName != null) 'document_name': documentName,
      if (content != null) 'content': content,
      if (chunkIndex != null) 'chunk_index': chunkIndex,
      if (embedding != null) 'embedding': embedding,
      if (categoria != null) 'categoria': categoria,
      if (metadata != null) 'metadata': metadata,
      if (searchText != null) 'search_text': searchText,
      if (rowid != null) 'rowid': rowid,
    });
  }

  KnowledgeChunksCompanion copyWith(
      {Value<String>? id,
      Value<String>? documentId,
      Value<String>? documentName,
      Value<String>? content,
      Value<int>? chunkIndex,
      Value<String>? embedding,
      Value<String?>? categoria,
      Value<String?>? metadata,
      Value<String>? searchText,
      Value<int>? rowid}) {
    return KnowledgeChunksCompanion(
      id: id ?? this.id,
      documentId: documentId ?? this.documentId,
      documentName: documentName ?? this.documentName,
      content: content ?? this.content,
      chunkIndex: chunkIndex ?? this.chunkIndex,
      embedding: embedding ?? this.embedding,
      categoria: categoria ?? this.categoria,
      metadata: metadata ?? this.metadata,
      searchText: searchText ?? this.searchText,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (documentId.present) {
      map['document_id'] = Variable<String>(documentId.value);
    }
    if (documentName.present) {
      map['document_name'] = Variable<String>(documentName.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (chunkIndex.present) {
      map['chunk_index'] = Variable<int>(chunkIndex.value);
    }
    if (embedding.present) {
      map['embedding'] = Variable<String>(embedding.value);
    }
    if (categoria.present) {
      map['categoria'] = Variable<String>(categoria.value);
    }
    if (metadata.present) {
      map['metadata'] = Variable<String>(metadata.value);
    }
    if (searchText.present) {
      map['search_text'] = Variable<String>(searchText.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('KnowledgeChunksCompanion(')
          ..write('id: $id, ')
          ..write('documentId: $documentId, ')
          ..write('documentName: $documentName, ')
          ..write('content: $content, ')
          ..write('chunkIndex: $chunkIndex, ')
          ..write('embedding: $embedding, ')
          ..write('categoria: $categoria, ')
          ..write('metadata: $metadata, ')
          ..write('searchText: $searchText, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CuadernosTable extends Cuadernos
    with TableInfo<$CuadernosTable, CuadernoEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CuadernosTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _nombreMeta = const VerificationMeta('nombre');
  @override
  late final GeneratedColumn<String> nombre = GeneratedColumn<String>(
      'nombre', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _creadoMeta = const VerificationMeta('creado');
  @override
  late final GeneratedColumn<DateTime> creado = GeneratedColumn<DateTime>(
      'creado', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _actualizadoMeta =
      const VerificationMeta('actualizado');
  @override
  late final GeneratedColumn<DateTime> actualizado = GeneratedColumn<DateTime>(
      'actualizado', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [id, nombre, creado, actualizado];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'cuadernos';
  @override
  VerificationContext validateIntegrity(Insertable<CuadernoEntry> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('nombre')) {
      context.handle(_nombreMeta,
          nombre.isAcceptableOrUnknown(data['nombre']!, _nombreMeta));
    } else if (isInserting) {
      context.missing(_nombreMeta);
    }
    if (data.containsKey('creado')) {
      context.handle(_creadoMeta,
          creado.isAcceptableOrUnknown(data['creado']!, _creadoMeta));
    } else if (isInserting) {
      context.missing(_creadoMeta);
    }
    if (data.containsKey('actualizado')) {
      context.handle(
          _actualizadoMeta,
          actualizado.isAcceptableOrUnknown(
              data['actualizado']!, _actualizadoMeta));
    } else if (isInserting) {
      context.missing(_actualizadoMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CuadernoEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CuadernoEntry(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      nombre: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}nombre'])!,
      creado: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}creado'])!,
      actualizado: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}actualizado'])!,
    );
  }

  @override
  $CuadernosTable createAlias(String alias) {
    return $CuadernosTable(attachedDatabase, alias);
  }
}

class CuadernoEntry extends DataClass implements Insertable<CuadernoEntry> {
  final String id;
  final String nombre;
  final DateTime creado;
  final DateTime actualizado;
  const CuadernoEntry(
      {required this.id,
      required this.nombre,
      required this.creado,
      required this.actualizado});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['nombre'] = Variable<String>(nombre);
    map['creado'] = Variable<DateTime>(creado);
    map['actualizado'] = Variable<DateTime>(actualizado);
    return map;
  }

  CuadernosCompanion toCompanion(bool nullToAbsent) {
    return CuadernosCompanion(
      id: Value(id),
      nombre: Value(nombre),
      creado: Value(creado),
      actualizado: Value(actualizado),
    );
  }

  factory CuadernoEntry.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CuadernoEntry(
      id: serializer.fromJson<String>(json['id']),
      nombre: serializer.fromJson<String>(json['nombre']),
      creado: serializer.fromJson<DateTime>(json['creado']),
      actualizado: serializer.fromJson<DateTime>(json['actualizado']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'nombre': serializer.toJson<String>(nombre),
      'creado': serializer.toJson<DateTime>(creado),
      'actualizado': serializer.toJson<DateTime>(actualizado),
    };
  }

  CuadernoEntry copyWith(
          {String? id,
          String? nombre,
          DateTime? creado,
          DateTime? actualizado}) =>
      CuadernoEntry(
        id: id ?? this.id,
        nombre: nombre ?? this.nombre,
        creado: creado ?? this.creado,
        actualizado: actualizado ?? this.actualizado,
      );
  CuadernoEntry copyWithCompanion(CuadernosCompanion data) {
    return CuadernoEntry(
      id: data.id.present ? data.id.value : this.id,
      nombre: data.nombre.present ? data.nombre.value : this.nombre,
      creado: data.creado.present ? data.creado.value : this.creado,
      actualizado:
          data.actualizado.present ? data.actualizado.value : this.actualizado,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CuadernoEntry(')
          ..write('id: $id, ')
          ..write('nombre: $nombre, ')
          ..write('creado: $creado, ')
          ..write('actualizado: $actualizado')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, nombre, creado, actualizado);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CuadernoEntry &&
          other.id == this.id &&
          other.nombre == this.nombre &&
          other.creado == this.creado &&
          other.actualizado == this.actualizado);
}

class CuadernosCompanion extends UpdateCompanion<CuadernoEntry> {
  final Value<String> id;
  final Value<String> nombre;
  final Value<DateTime> creado;
  final Value<DateTime> actualizado;
  final Value<int> rowid;
  const CuadernosCompanion({
    this.id = const Value.absent(),
    this.nombre = const Value.absent(),
    this.creado = const Value.absent(),
    this.actualizado = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CuadernosCompanion.insert({
    required String id,
    required String nombre,
    required DateTime creado,
    required DateTime actualizado,
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        nombre = Value(nombre),
        creado = Value(creado),
        actualizado = Value(actualizado);
  static Insertable<CuadernoEntry> custom({
    Expression<String>? id,
    Expression<String>? nombre,
    Expression<DateTime>? creado,
    Expression<DateTime>? actualizado,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (nombre != null) 'nombre': nombre,
      if (creado != null) 'creado': creado,
      if (actualizado != null) 'actualizado': actualizado,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CuadernosCompanion copyWith(
      {Value<String>? id,
      Value<String>? nombre,
      Value<DateTime>? creado,
      Value<DateTime>? actualizado,
      Value<int>? rowid}) {
    return CuadernosCompanion(
      id: id ?? this.id,
      nombre: nombre ?? this.nombre,
      creado: creado ?? this.creado,
      actualizado: actualizado ?? this.actualizado,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (nombre.present) {
      map['nombre'] = Variable<String>(nombre.value);
    }
    if (creado.present) {
      map['creado'] = Variable<DateTime>(creado.value);
    }
    if (actualizado.present) {
      map['actualizado'] = Variable<DateTime>(actualizado.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CuadernosCompanion(')
          ..write('id: $id, ')
          ..write('nombre: $nombre, ')
          ..write('creado: $creado, ')
          ..write('actualizado: $actualizado, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CuadernoDocumentosTable extends CuadernoDocumentos
    with TableInfo<$CuadernoDocumentosTable, CuadernoDocumentoEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CuadernoDocumentosTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _cuadernoIdMeta =
      const VerificationMeta('cuadernoId');
  @override
  late final GeneratedColumn<String> cuadernoId = GeneratedColumn<String>(
      'cuaderno_id', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: true,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('REFERENCES cuadernos (id)'));
  static const VerificationMeta _documentIdMeta =
      const VerificationMeta('documentId');
  @override
  late final GeneratedColumn<String> documentId = GeneratedColumn<String>(
      'document_id', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: true,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('REFERENCES documents (id)'));
  static const VerificationMeta _activaMeta = const VerificationMeta('activa');
  @override
  late final GeneratedColumn<bool> activa = GeneratedColumn<bool>(
      'activa', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("activa" IN (0, 1))'),
      defaultValue: const Constant(true));
  @override
  List<GeneratedColumn> get $columns => [cuadernoId, documentId, activa];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'cuaderno_documentos';
  @override
  VerificationContext validateIntegrity(
      Insertable<CuadernoDocumentoEntry> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('cuaderno_id')) {
      context.handle(
          _cuadernoIdMeta,
          cuadernoId.isAcceptableOrUnknown(
              data['cuaderno_id']!, _cuadernoIdMeta));
    } else if (isInserting) {
      context.missing(_cuadernoIdMeta);
    }
    if (data.containsKey('document_id')) {
      context.handle(
          _documentIdMeta,
          documentId.isAcceptableOrUnknown(
              data['document_id']!, _documentIdMeta));
    } else if (isInserting) {
      context.missing(_documentIdMeta);
    }
    if (data.containsKey('activa')) {
      context.handle(_activaMeta,
          activa.isAcceptableOrUnknown(data['activa']!, _activaMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {cuadernoId, documentId};
  @override
  CuadernoDocumentoEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CuadernoDocumentoEntry(
      cuadernoId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}cuaderno_id'])!,
      documentId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}document_id'])!,
      activa: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}activa'])!,
    );
  }

  @override
  $CuadernoDocumentosTable createAlias(String alias) {
    return $CuadernoDocumentosTable(attachedDatabase, alias);
  }
}

class CuadernoDocumentoEntry extends DataClass
    implements Insertable<CuadernoDocumentoEntry> {
  final String cuadernoId;
  final String documentId;

  /// Marcada para consultarse, o apartada sin quitarla del cuaderno.
  final bool activa;
  const CuadernoDocumentoEntry(
      {required this.cuadernoId,
      required this.documentId,
      required this.activa});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['cuaderno_id'] = Variable<String>(cuadernoId);
    map['document_id'] = Variable<String>(documentId);
    map['activa'] = Variable<bool>(activa);
    return map;
  }

  CuadernoDocumentosCompanion toCompanion(bool nullToAbsent) {
    return CuadernoDocumentosCompanion(
      cuadernoId: Value(cuadernoId),
      documentId: Value(documentId),
      activa: Value(activa),
    );
  }

  factory CuadernoDocumentoEntry.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CuadernoDocumentoEntry(
      cuadernoId: serializer.fromJson<String>(json['cuadernoId']),
      documentId: serializer.fromJson<String>(json['documentId']),
      activa: serializer.fromJson<bool>(json['activa']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'cuadernoId': serializer.toJson<String>(cuadernoId),
      'documentId': serializer.toJson<String>(documentId),
      'activa': serializer.toJson<bool>(activa),
    };
  }

  CuadernoDocumentoEntry copyWith(
          {String? cuadernoId, String? documentId, bool? activa}) =>
      CuadernoDocumentoEntry(
        cuadernoId: cuadernoId ?? this.cuadernoId,
        documentId: documentId ?? this.documentId,
        activa: activa ?? this.activa,
      );
  CuadernoDocumentoEntry copyWithCompanion(CuadernoDocumentosCompanion data) {
    return CuadernoDocumentoEntry(
      cuadernoId:
          data.cuadernoId.present ? data.cuadernoId.value : this.cuadernoId,
      documentId:
          data.documentId.present ? data.documentId.value : this.documentId,
      activa: data.activa.present ? data.activa.value : this.activa,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CuadernoDocumentoEntry(')
          ..write('cuadernoId: $cuadernoId, ')
          ..write('documentId: $documentId, ')
          ..write('activa: $activa')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(cuadernoId, documentId, activa);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CuadernoDocumentoEntry &&
          other.cuadernoId == this.cuadernoId &&
          other.documentId == this.documentId &&
          other.activa == this.activa);
}

class CuadernoDocumentosCompanion
    extends UpdateCompanion<CuadernoDocumentoEntry> {
  final Value<String> cuadernoId;
  final Value<String> documentId;
  final Value<bool> activa;
  final Value<int> rowid;
  const CuadernoDocumentosCompanion({
    this.cuadernoId = const Value.absent(),
    this.documentId = const Value.absent(),
    this.activa = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CuadernoDocumentosCompanion.insert({
    required String cuadernoId,
    required String documentId,
    this.activa = const Value.absent(),
    this.rowid = const Value.absent(),
  })  : cuadernoId = Value(cuadernoId),
        documentId = Value(documentId);
  static Insertable<CuadernoDocumentoEntry> custom({
    Expression<String>? cuadernoId,
    Expression<String>? documentId,
    Expression<bool>? activa,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (cuadernoId != null) 'cuaderno_id': cuadernoId,
      if (documentId != null) 'document_id': documentId,
      if (activa != null) 'activa': activa,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CuadernoDocumentosCompanion copyWith(
      {Value<String>? cuadernoId,
      Value<String>? documentId,
      Value<bool>? activa,
      Value<int>? rowid}) {
    return CuadernoDocumentosCompanion(
      cuadernoId: cuadernoId ?? this.cuadernoId,
      documentId: documentId ?? this.documentId,
      activa: activa ?? this.activa,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (cuadernoId.present) {
      map['cuaderno_id'] = Variable<String>(cuadernoId.value);
    }
    if (documentId.present) {
      map['document_id'] = Variable<String>(documentId.value);
    }
    if (activa.present) {
      map['activa'] = Variable<bool>(activa.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CuadernoDocumentosCompanion(')
          ..write('cuadernoId: $cuadernoId, ')
          ..write('documentId: $documentId, ')
          ..write('activa: $activa, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AuditLogsTable extends AuditLogs
    with TableInfo<$AuditLogsTable, AuditLogEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AuditLogsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _messageIdMeta =
      const VerificationMeta('messageId');
  @override
  late final GeneratedColumn<String> messageId = GeneratedColumn<String>(
      'message_id', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: true,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('REFERENCES messages (id)'));
  static const VerificationMeta _userQueryMeta =
      const VerificationMeta('userQuery');
  @override
  late final GeneratedColumn<String> userQuery = GeneratedColumn<String>(
      'user_query', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _aiResponseMeta =
      const VerificationMeta('aiResponse');
  @override
  late final GeneratedColumn<String> aiResponse = GeneratedColumn<String>(
      'ai_response', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _modelUsedMeta =
      const VerificationMeta('modelUsed');
  @override
  late final GeneratedColumn<String> modelUsed = GeneratedColumn<String>(
      'model_used', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _ragChunksIdsMeta =
      const VerificationMeta('ragChunksIds');
  @override
  late final GeneratedColumn<String> ragChunksIds = GeneratedColumn<String>(
      'rag_chunks_ids', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _timestampMeta =
      const VerificationMeta('timestamp');
  @override
  late final GeneratedColumn<DateTime> timestamp = GeneratedColumn<DateTime>(
      'timestamp', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        messageId,
        userQuery,
        aiResponse,
        modelUsed,
        ragChunksIds,
        timestamp
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'audit_logs';
  @override
  VerificationContext validateIntegrity(Insertable<AuditLogEntry> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('message_id')) {
      context.handle(_messageIdMeta,
          messageId.isAcceptableOrUnknown(data['message_id']!, _messageIdMeta));
    } else if (isInserting) {
      context.missing(_messageIdMeta);
    }
    if (data.containsKey('user_query')) {
      context.handle(_userQueryMeta,
          userQuery.isAcceptableOrUnknown(data['user_query']!, _userQueryMeta));
    } else if (isInserting) {
      context.missing(_userQueryMeta);
    }
    if (data.containsKey('ai_response')) {
      context.handle(
          _aiResponseMeta,
          aiResponse.isAcceptableOrUnknown(
              data['ai_response']!, _aiResponseMeta));
    } else if (isInserting) {
      context.missing(_aiResponseMeta);
    }
    if (data.containsKey('model_used')) {
      context.handle(_modelUsedMeta,
          modelUsed.isAcceptableOrUnknown(data['model_used']!, _modelUsedMeta));
    } else if (isInserting) {
      context.missing(_modelUsedMeta);
    }
    if (data.containsKey('rag_chunks_ids')) {
      context.handle(
          _ragChunksIdsMeta,
          ragChunksIds.isAcceptableOrUnknown(
              data['rag_chunks_ids']!, _ragChunksIdsMeta));
    }
    if (data.containsKey('timestamp')) {
      context.handle(_timestampMeta,
          timestamp.isAcceptableOrUnknown(data['timestamp']!, _timestampMeta));
    } else if (isInserting) {
      context.missing(_timestampMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AuditLogEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AuditLogEntry(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      messageId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}message_id'])!,
      userQuery: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}user_query'])!,
      aiResponse: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}ai_response'])!,
      modelUsed: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}model_used'])!,
      ragChunksIds: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}rag_chunks_ids']),
      timestamp: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}timestamp'])!,
    );
  }

  @override
  $AuditLogsTable createAlias(String alias) {
    return $AuditLogsTable(attachedDatabase, alias);
  }
}

class AuditLogEntry extends DataClass implements Insertable<AuditLogEntry> {
  final String id;
  final String messageId;
  final String userQuery;
  final String aiResponse;
  final String modelUsed;
  final String? ragChunksIds;
  final DateTime timestamp;
  const AuditLogEntry(
      {required this.id,
      required this.messageId,
      required this.userQuery,
      required this.aiResponse,
      required this.modelUsed,
      this.ragChunksIds,
      required this.timestamp});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['message_id'] = Variable<String>(messageId);
    map['user_query'] = Variable<String>(userQuery);
    map['ai_response'] = Variable<String>(aiResponse);
    map['model_used'] = Variable<String>(modelUsed);
    if (!nullToAbsent || ragChunksIds != null) {
      map['rag_chunks_ids'] = Variable<String>(ragChunksIds);
    }
    map['timestamp'] = Variable<DateTime>(timestamp);
    return map;
  }

  AuditLogsCompanion toCompanion(bool nullToAbsent) {
    return AuditLogsCompanion(
      id: Value(id),
      messageId: Value(messageId),
      userQuery: Value(userQuery),
      aiResponse: Value(aiResponse),
      modelUsed: Value(modelUsed),
      ragChunksIds: ragChunksIds == null && nullToAbsent
          ? const Value.absent()
          : Value(ragChunksIds),
      timestamp: Value(timestamp),
    );
  }

  factory AuditLogEntry.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AuditLogEntry(
      id: serializer.fromJson<String>(json['id']),
      messageId: serializer.fromJson<String>(json['messageId']),
      userQuery: serializer.fromJson<String>(json['userQuery']),
      aiResponse: serializer.fromJson<String>(json['aiResponse']),
      modelUsed: serializer.fromJson<String>(json['modelUsed']),
      ragChunksIds: serializer.fromJson<String?>(json['ragChunksIds']),
      timestamp: serializer.fromJson<DateTime>(json['timestamp']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'messageId': serializer.toJson<String>(messageId),
      'userQuery': serializer.toJson<String>(userQuery),
      'aiResponse': serializer.toJson<String>(aiResponse),
      'modelUsed': serializer.toJson<String>(modelUsed),
      'ragChunksIds': serializer.toJson<String?>(ragChunksIds),
      'timestamp': serializer.toJson<DateTime>(timestamp),
    };
  }

  AuditLogEntry copyWith(
          {String? id,
          String? messageId,
          String? userQuery,
          String? aiResponse,
          String? modelUsed,
          Value<String?> ragChunksIds = const Value.absent(),
          DateTime? timestamp}) =>
      AuditLogEntry(
        id: id ?? this.id,
        messageId: messageId ?? this.messageId,
        userQuery: userQuery ?? this.userQuery,
        aiResponse: aiResponse ?? this.aiResponse,
        modelUsed: modelUsed ?? this.modelUsed,
        ragChunksIds:
            ragChunksIds.present ? ragChunksIds.value : this.ragChunksIds,
        timestamp: timestamp ?? this.timestamp,
      );
  AuditLogEntry copyWithCompanion(AuditLogsCompanion data) {
    return AuditLogEntry(
      id: data.id.present ? data.id.value : this.id,
      messageId: data.messageId.present ? data.messageId.value : this.messageId,
      userQuery: data.userQuery.present ? data.userQuery.value : this.userQuery,
      aiResponse:
          data.aiResponse.present ? data.aiResponse.value : this.aiResponse,
      modelUsed: data.modelUsed.present ? data.modelUsed.value : this.modelUsed,
      ragChunksIds: data.ragChunksIds.present
          ? data.ragChunksIds.value
          : this.ragChunksIds,
      timestamp: data.timestamp.present ? data.timestamp.value : this.timestamp,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AuditLogEntry(')
          ..write('id: $id, ')
          ..write('messageId: $messageId, ')
          ..write('userQuery: $userQuery, ')
          ..write('aiResponse: $aiResponse, ')
          ..write('modelUsed: $modelUsed, ')
          ..write('ragChunksIds: $ragChunksIds, ')
          ..write('timestamp: $timestamp')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id, messageId, userQuery, aiResponse, modelUsed, ragChunksIds, timestamp);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AuditLogEntry &&
          other.id == this.id &&
          other.messageId == this.messageId &&
          other.userQuery == this.userQuery &&
          other.aiResponse == this.aiResponse &&
          other.modelUsed == this.modelUsed &&
          other.ragChunksIds == this.ragChunksIds &&
          other.timestamp == this.timestamp);
}

class AuditLogsCompanion extends UpdateCompanion<AuditLogEntry> {
  final Value<String> id;
  final Value<String> messageId;
  final Value<String> userQuery;
  final Value<String> aiResponse;
  final Value<String> modelUsed;
  final Value<String?> ragChunksIds;
  final Value<DateTime> timestamp;
  final Value<int> rowid;
  const AuditLogsCompanion({
    this.id = const Value.absent(),
    this.messageId = const Value.absent(),
    this.userQuery = const Value.absent(),
    this.aiResponse = const Value.absent(),
    this.modelUsed = const Value.absent(),
    this.ragChunksIds = const Value.absent(),
    this.timestamp = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AuditLogsCompanion.insert({
    required String id,
    required String messageId,
    required String userQuery,
    required String aiResponse,
    required String modelUsed,
    this.ragChunksIds = const Value.absent(),
    required DateTime timestamp,
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        messageId = Value(messageId),
        userQuery = Value(userQuery),
        aiResponse = Value(aiResponse),
        modelUsed = Value(modelUsed),
        timestamp = Value(timestamp);
  static Insertable<AuditLogEntry> custom({
    Expression<String>? id,
    Expression<String>? messageId,
    Expression<String>? userQuery,
    Expression<String>? aiResponse,
    Expression<String>? modelUsed,
    Expression<String>? ragChunksIds,
    Expression<DateTime>? timestamp,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (messageId != null) 'message_id': messageId,
      if (userQuery != null) 'user_query': userQuery,
      if (aiResponse != null) 'ai_response': aiResponse,
      if (modelUsed != null) 'model_used': modelUsed,
      if (ragChunksIds != null) 'rag_chunks_ids': ragChunksIds,
      if (timestamp != null) 'timestamp': timestamp,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AuditLogsCompanion copyWith(
      {Value<String>? id,
      Value<String>? messageId,
      Value<String>? userQuery,
      Value<String>? aiResponse,
      Value<String>? modelUsed,
      Value<String?>? ragChunksIds,
      Value<DateTime>? timestamp,
      Value<int>? rowid}) {
    return AuditLogsCompanion(
      id: id ?? this.id,
      messageId: messageId ?? this.messageId,
      userQuery: userQuery ?? this.userQuery,
      aiResponse: aiResponse ?? this.aiResponse,
      modelUsed: modelUsed ?? this.modelUsed,
      ragChunksIds: ragChunksIds ?? this.ragChunksIds,
      timestamp: timestamp ?? this.timestamp,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (messageId.present) {
      map['message_id'] = Variable<String>(messageId.value);
    }
    if (userQuery.present) {
      map['user_query'] = Variable<String>(userQuery.value);
    }
    if (aiResponse.present) {
      map['ai_response'] = Variable<String>(aiResponse.value);
    }
    if (modelUsed.present) {
      map['model_used'] = Variable<String>(modelUsed.value);
    }
    if (ragChunksIds.present) {
      map['rag_chunks_ids'] = Variable<String>(ragChunksIds.value);
    }
    if (timestamp.present) {
      map['timestamp'] = Variable<DateTime>(timestamp.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AuditLogsCompanion(')
          ..write('id: $id, ')
          ..write('messageId: $messageId, ')
          ..write('userQuery: $userQuery, ')
          ..write('aiResponse: $aiResponse, ')
          ..write('modelUsed: $modelUsed, ')
          ..write('ragChunksIds: $ragChunksIds, ')
          ..write('timestamp: $timestamp, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ConversationsTable conversations = $ConversationsTable(this);
  late final $MessagesTable messages = $MessagesTable(this);
  late final $DocumentsTable documents = $DocumentsTable(this);
  late final $KnowledgeChunksTable knowledgeChunks =
      $KnowledgeChunksTable(this);
  late final $CuadernosTable cuadernos = $CuadernosTable(this);
  late final $CuadernoDocumentosTable cuadernoDocumentos =
      $CuadernoDocumentosTable(this);
  late final $AuditLogsTable auditLogs = $AuditLogsTable(this);
  late final ConversationsDao conversationsDao =
      ConversationsDao(this as AppDatabase);
  late final KnowledgeDao knowledgeDao = KnowledgeDao(this as AppDatabase);
  late final AuditDao auditDao = AuditDao(this as AppDatabase);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
        conversations,
        messages,
        documents,
        knowledgeChunks,
        cuadernos,
        cuadernoDocumentos,
        auditLogs
      ];
}

typedef $$ConversationsTableCreateCompanionBuilder = ConversationsCompanion
    Function({
  required String id,
  required String title,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<int> messageCount,
  Value<String?> cuadernoId,
  Value<int> rowid,
});
typedef $$ConversationsTableUpdateCompanionBuilder = ConversationsCompanion
    Function({
  Value<String> id,
  Value<String> title,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<int> messageCount,
  Value<String?> cuadernoId,
  Value<int> rowid,
});

final class $$ConversationsTableReferences extends BaseReferences<_$AppDatabase,
    $ConversationsTable, ConversationEntry> {
  $$ConversationsTableReferences(
      super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$MessagesTable, List<MessageEntry>>
      _messagesRefsTable(_$AppDatabase db) =>
          MultiTypedResultKey.fromTable(db.messages,
              aliasName: $_aliasNameGenerator(
                  db.conversations.id, db.messages.conversationId));

  $$MessagesTableProcessedTableManager get messagesRefs {
    final manager = $$MessagesTableTableManager($_db, $_db.messages).filter(
        (f) => f.conversationId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_messagesRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$ConversationsTableFilterComposer
    extends Composer<_$AppDatabase, $ConversationsTable> {
  $$ConversationsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get messageCount => $composableBuilder(
      column: $table.messageCount, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get cuadernoId => $composableBuilder(
      column: $table.cuadernoId, builder: (column) => ColumnFilters(column));

  Expression<bool> messagesRefs(
      Expression<bool> Function($$MessagesTableFilterComposer f) f) {
    final $$MessagesTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.messages,
        getReferencedColumn: (t) => t.conversationId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$MessagesTableFilterComposer(
              $db: $db,
              $table: $db.messages,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$ConversationsTableOrderingComposer
    extends Composer<_$AppDatabase, $ConversationsTable> {
  $$ConversationsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get messageCount => $composableBuilder(
      column: $table.messageCount,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get cuadernoId => $composableBuilder(
      column: $table.cuadernoId, builder: (column) => ColumnOrderings(column));
}

class $$ConversationsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ConversationsTable> {
  $$ConversationsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get messageCount => $composableBuilder(
      column: $table.messageCount, builder: (column) => column);

  GeneratedColumn<String> get cuadernoId => $composableBuilder(
      column: $table.cuadernoId, builder: (column) => column);

  Expression<T> messagesRefs<T extends Object>(
      Expression<T> Function($$MessagesTableAnnotationComposer a) f) {
    final $$MessagesTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.messages,
        getReferencedColumn: (t) => t.conversationId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$MessagesTableAnnotationComposer(
              $db: $db,
              $table: $db.messages,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$ConversationsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $ConversationsTable,
    ConversationEntry,
    $$ConversationsTableFilterComposer,
    $$ConversationsTableOrderingComposer,
    $$ConversationsTableAnnotationComposer,
    $$ConversationsTableCreateCompanionBuilder,
    $$ConversationsTableUpdateCompanionBuilder,
    (ConversationEntry, $$ConversationsTableReferences),
    ConversationEntry,
    PrefetchHooks Function({bool messagesRefs})> {
  $$ConversationsTableTableManager(_$AppDatabase db, $ConversationsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ConversationsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ConversationsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ConversationsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> title = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
            Value<int> messageCount = const Value.absent(),
            Value<String?> cuadernoId = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              ConversationsCompanion(
            id: id,
            title: title,
            createdAt: createdAt,
            updatedAt: updatedAt,
            messageCount: messageCount,
            cuadernoId: cuadernoId,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String id,
            required String title,
            required DateTime createdAt,
            required DateTime updatedAt,
            Value<int> messageCount = const Value.absent(),
            Value<String?> cuadernoId = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              ConversationsCompanion.insert(
            id: id,
            title: title,
            createdAt: createdAt,
            updatedAt: updatedAt,
            messageCount: messageCount,
            cuadernoId: cuadernoId,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$ConversationsTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({messagesRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (messagesRefs) db.messages],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (messagesRefs)
                    await $_getPrefetchedData<ConversationEntry,
                            $ConversationsTable, MessageEntry>(
                        currentTable: table,
                        referencedTable: $$ConversationsTableReferences
                            ._messagesRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$ConversationsTableReferences(db, table, p0)
                                .messagesRefs,
                        referencedItemsForCurrentItem:
                            (item, referencedItems) => referencedItems
                                .where((e) => e.conversationId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$ConversationsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $ConversationsTable,
    ConversationEntry,
    $$ConversationsTableFilterComposer,
    $$ConversationsTableOrderingComposer,
    $$ConversationsTableAnnotationComposer,
    $$ConversationsTableCreateCompanionBuilder,
    $$ConversationsTableUpdateCompanionBuilder,
    (ConversationEntry, $$ConversationsTableReferences),
    ConversationEntry,
    PrefetchHooks Function({bool messagesRefs})>;
typedef $$MessagesTableCreateCompanionBuilder = MessagesCompanion Function({
  required String id,
  required String conversationId,
  required String role,
  required String content,
  required DateTime timestamp,
  Value<String?> sources,
  Value<int> rowid,
});
typedef $$MessagesTableUpdateCompanionBuilder = MessagesCompanion Function({
  Value<String> id,
  Value<String> conversationId,
  Value<String> role,
  Value<String> content,
  Value<DateTime> timestamp,
  Value<String?> sources,
  Value<int> rowid,
});

final class $$MessagesTableReferences
    extends BaseReferences<_$AppDatabase, $MessagesTable, MessageEntry> {
  $$MessagesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ConversationsTable _conversationIdTable(_$AppDatabase db) =>
      db.conversations.createAlias($_aliasNameGenerator(
          db.messages.conversationId, db.conversations.id));

  $$ConversationsTableProcessedTableManager get conversationId {
    final $_column = $_itemColumn<String>('conversation_id')!;

    final manager = $$ConversationsTableTableManager($_db, $_db.conversations)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_conversationIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }

  static MultiTypedResultKey<$AuditLogsTable, List<AuditLogEntry>>
      _auditLogsRefsTable(_$AppDatabase db) =>
          MultiTypedResultKey.fromTable(db.auditLogs,
              aliasName:
                  $_aliasNameGenerator(db.messages.id, db.auditLogs.messageId));

  $$AuditLogsTableProcessedTableManager get auditLogsRefs {
    final manager = $$AuditLogsTableTableManager($_db, $_db.auditLogs)
        .filter((f) => f.messageId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_auditLogsRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$MessagesTableFilterComposer
    extends Composer<_$AppDatabase, $MessagesTable> {
  $$MessagesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get role => $composableBuilder(
      column: $table.role, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get content => $composableBuilder(
      column: $table.content, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get timestamp => $composableBuilder(
      column: $table.timestamp, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get sources => $composableBuilder(
      column: $table.sources, builder: (column) => ColumnFilters(column));

  $$ConversationsTableFilterComposer get conversationId {
    final $$ConversationsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.conversationId,
        referencedTable: $db.conversations,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ConversationsTableFilterComposer(
              $db: $db,
              $table: $db.conversations,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  Expression<bool> auditLogsRefs(
      Expression<bool> Function($$AuditLogsTableFilterComposer f) f) {
    final $$AuditLogsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.auditLogs,
        getReferencedColumn: (t) => t.messageId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$AuditLogsTableFilterComposer(
              $db: $db,
              $table: $db.auditLogs,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$MessagesTableOrderingComposer
    extends Composer<_$AppDatabase, $MessagesTable> {
  $$MessagesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get role => $composableBuilder(
      column: $table.role, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get content => $composableBuilder(
      column: $table.content, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get timestamp => $composableBuilder(
      column: $table.timestamp, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get sources => $composableBuilder(
      column: $table.sources, builder: (column) => ColumnOrderings(column));

  $$ConversationsTableOrderingComposer get conversationId {
    final $$ConversationsTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.conversationId,
        referencedTable: $db.conversations,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ConversationsTableOrderingComposer(
              $db: $db,
              $table: $db.conversations,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$MessagesTableAnnotationComposer
    extends Composer<_$AppDatabase, $MessagesTable> {
  $$MessagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get role =>
      $composableBuilder(column: $table.role, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<DateTime> get timestamp =>
      $composableBuilder(column: $table.timestamp, builder: (column) => column);

  GeneratedColumn<String> get sources =>
      $composableBuilder(column: $table.sources, builder: (column) => column);

  $$ConversationsTableAnnotationComposer get conversationId {
    final $$ConversationsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.conversationId,
        referencedTable: $db.conversations,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ConversationsTableAnnotationComposer(
              $db: $db,
              $table: $db.conversations,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  Expression<T> auditLogsRefs<T extends Object>(
      Expression<T> Function($$AuditLogsTableAnnotationComposer a) f) {
    final $$AuditLogsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.auditLogs,
        getReferencedColumn: (t) => t.messageId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$AuditLogsTableAnnotationComposer(
              $db: $db,
              $table: $db.auditLogs,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$MessagesTableTableManager extends RootTableManager<
    _$AppDatabase,
    $MessagesTable,
    MessageEntry,
    $$MessagesTableFilterComposer,
    $$MessagesTableOrderingComposer,
    $$MessagesTableAnnotationComposer,
    $$MessagesTableCreateCompanionBuilder,
    $$MessagesTableUpdateCompanionBuilder,
    (MessageEntry, $$MessagesTableReferences),
    MessageEntry,
    PrefetchHooks Function({bool conversationId, bool auditLogsRefs})> {
  $$MessagesTableTableManager(_$AppDatabase db, $MessagesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MessagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MessagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MessagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> conversationId = const Value.absent(),
            Value<String> role = const Value.absent(),
            Value<String> content = const Value.absent(),
            Value<DateTime> timestamp = const Value.absent(),
            Value<String?> sources = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              MessagesCompanion(
            id: id,
            conversationId: conversationId,
            role: role,
            content: content,
            timestamp: timestamp,
            sources: sources,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String id,
            required String conversationId,
            required String role,
            required String content,
            required DateTime timestamp,
            Value<String?> sources = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              MessagesCompanion.insert(
            id: id,
            conversationId: conversationId,
            role: role,
            content: content,
            timestamp: timestamp,
            sources: sources,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) =>
                  (e.readTable(table), $$MessagesTableReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: (
              {conversationId = false, auditLogsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (auditLogsRefs) db.auditLogs],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (conversationId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.conversationId,
                    referencedTable:
                        $$MessagesTableReferences._conversationIdTable(db),
                    referencedColumn:
                        $$MessagesTableReferences._conversationIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [
                  if (auditLogsRefs)
                    await $_getPrefetchedData<MessageEntry, $MessagesTable,
                            AuditLogEntry>(
                        currentTable: table,
                        referencedTable:
                            $$MessagesTableReferences._auditLogsRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$MessagesTableReferences(db, table, p0)
                                .auditLogsRefs,
                        referencedItemsForCurrentItem:
                            (item, referencedItems) => referencedItems
                                .where((e) => e.messageId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$MessagesTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $MessagesTable,
    MessageEntry,
    $$MessagesTableFilterComposer,
    $$MessagesTableOrderingComposer,
    $$MessagesTableAnnotationComposer,
    $$MessagesTableCreateCompanionBuilder,
    $$MessagesTableUpdateCompanionBuilder,
    (MessageEntry, $$MessagesTableReferences),
    MessageEntry,
    PrefetchHooks Function({bool conversationId, bool auditLogsRefs})>;
typedef $$DocumentsTableCreateCompanionBuilder = DocumentsCompanion Function({
  required String id,
  required String name,
  required String path,
  Value<int> chunkCount,
  required DateTime addedAt,
  Value<int> sizeKb,
  Value<String?> resumen,
  Value<int> rowid,
});
typedef $$DocumentsTableUpdateCompanionBuilder = DocumentsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> path,
  Value<int> chunkCount,
  Value<DateTime> addedAt,
  Value<int> sizeKb,
  Value<String?> resumen,
  Value<int> rowid,
});

final class $$DocumentsTableReferences
    extends BaseReferences<_$AppDatabase, $DocumentsTable, DocumentEntry> {
  $$DocumentsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$KnowledgeChunksTable, List<KnowledgeChunkEntry>>
      _knowledgeChunksRefsTable(_$AppDatabase db) =>
          MultiTypedResultKey.fromTable(db.knowledgeChunks,
              aliasName: $_aliasNameGenerator(
                  db.documents.id, db.knowledgeChunks.documentId));

  $$KnowledgeChunksTableProcessedTableManager get knowledgeChunksRefs {
    final manager = $$KnowledgeChunksTableTableManager(
            $_db, $_db.knowledgeChunks)
        .filter((f) => f.documentId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache =
        $_typedResult.readTableOrNull(_knowledgeChunksRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$CuadernoDocumentosTable,
      List<CuadernoDocumentoEntry>> _cuadernoDocumentosRefsTable(
          _$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.cuadernoDocumentos,
          aliasName: $_aliasNameGenerator(
              db.documents.id, db.cuadernoDocumentos.documentId));

  $$CuadernoDocumentosTableProcessedTableManager get cuadernoDocumentosRefs {
    final manager = $$CuadernoDocumentosTableTableManager(
            $_db, $_db.cuadernoDocumentos)
        .filter((f) => f.documentId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache =
        $_typedResult.readTableOrNull(_cuadernoDocumentosRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$DocumentsTableFilterComposer
    extends Composer<_$AppDatabase, $DocumentsTable> {
  $$DocumentsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get path => $composableBuilder(
      column: $table.path, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get chunkCount => $composableBuilder(
      column: $table.chunkCount, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get addedAt => $composableBuilder(
      column: $table.addedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get sizeKb => $composableBuilder(
      column: $table.sizeKb, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get resumen => $composableBuilder(
      column: $table.resumen, builder: (column) => ColumnFilters(column));

  Expression<bool> knowledgeChunksRefs(
      Expression<bool> Function($$KnowledgeChunksTableFilterComposer f) f) {
    final $$KnowledgeChunksTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.knowledgeChunks,
        getReferencedColumn: (t) => t.documentId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$KnowledgeChunksTableFilterComposer(
              $db: $db,
              $table: $db.knowledgeChunks,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<bool> cuadernoDocumentosRefs(
      Expression<bool> Function($$CuadernoDocumentosTableFilterComposer f) f) {
    final $$CuadernoDocumentosTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.cuadernoDocumentos,
        getReferencedColumn: (t) => t.documentId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$CuadernoDocumentosTableFilterComposer(
              $db: $db,
              $table: $db.cuadernoDocumentos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$DocumentsTableOrderingComposer
    extends Composer<_$AppDatabase, $DocumentsTable> {
  $$DocumentsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get path => $composableBuilder(
      column: $table.path, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get chunkCount => $composableBuilder(
      column: $table.chunkCount, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get addedAt => $composableBuilder(
      column: $table.addedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get sizeKb => $composableBuilder(
      column: $table.sizeKb, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get resumen => $composableBuilder(
      column: $table.resumen, builder: (column) => ColumnOrderings(column));
}

class $$DocumentsTableAnnotationComposer
    extends Composer<_$AppDatabase, $DocumentsTable> {
  $$DocumentsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get path =>
      $composableBuilder(column: $table.path, builder: (column) => column);

  GeneratedColumn<int> get chunkCount => $composableBuilder(
      column: $table.chunkCount, builder: (column) => column);

  GeneratedColumn<DateTime> get addedAt =>
      $composableBuilder(column: $table.addedAt, builder: (column) => column);

  GeneratedColumn<int> get sizeKb =>
      $composableBuilder(column: $table.sizeKb, builder: (column) => column);

  GeneratedColumn<String> get resumen =>
      $composableBuilder(column: $table.resumen, builder: (column) => column);

  Expression<T> knowledgeChunksRefs<T extends Object>(
      Expression<T> Function($$KnowledgeChunksTableAnnotationComposer a) f) {
    final $$KnowledgeChunksTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.knowledgeChunks,
        getReferencedColumn: (t) => t.documentId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$KnowledgeChunksTableAnnotationComposer(
              $db: $db,
              $table: $db.knowledgeChunks,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<T> cuadernoDocumentosRefs<T extends Object>(
      Expression<T> Function($$CuadernoDocumentosTableAnnotationComposer a) f) {
    final $$CuadernoDocumentosTableAnnotationComposer composer =
        $composerBuilder(
            composer: this,
            getCurrentColumn: (t) => t.id,
            referencedTable: $db.cuadernoDocumentos,
            getReferencedColumn: (t) => t.documentId,
            builder: (joinBuilder,
                    {$addJoinBuilderToRootComposer,
                    $removeJoinBuilderFromRootComposer}) =>
                $$CuadernoDocumentosTableAnnotationComposer(
                  $db: $db,
                  $table: $db.cuadernoDocumentos,
                  $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                  joinBuilder: joinBuilder,
                  $removeJoinBuilderFromRootComposer:
                      $removeJoinBuilderFromRootComposer,
                ));
    return f(composer);
  }
}

class $$DocumentsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $DocumentsTable,
    DocumentEntry,
    $$DocumentsTableFilterComposer,
    $$DocumentsTableOrderingComposer,
    $$DocumentsTableAnnotationComposer,
    $$DocumentsTableCreateCompanionBuilder,
    $$DocumentsTableUpdateCompanionBuilder,
    (DocumentEntry, $$DocumentsTableReferences),
    DocumentEntry,
    PrefetchHooks Function(
        {bool knowledgeChunksRefs, bool cuadernoDocumentosRefs})> {
  $$DocumentsTableTableManager(_$AppDatabase db, $DocumentsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DocumentsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DocumentsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DocumentsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<String> path = const Value.absent(),
            Value<int> chunkCount = const Value.absent(),
            Value<DateTime> addedAt = const Value.absent(),
            Value<int> sizeKb = const Value.absent(),
            Value<String?> resumen = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              DocumentsCompanion(
            id: id,
            name: name,
            path: path,
            chunkCount: chunkCount,
            addedAt: addedAt,
            sizeKb: sizeKb,
            resumen: resumen,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String id,
            required String name,
            required String path,
            Value<int> chunkCount = const Value.absent(),
            required DateTime addedAt,
            Value<int> sizeKb = const Value.absent(),
            Value<String?> resumen = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              DocumentsCompanion.insert(
            id: id,
            name: name,
            path: path,
            chunkCount: chunkCount,
            addedAt: addedAt,
            sizeKb: sizeKb,
            resumen: resumen,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$DocumentsTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: (
              {knowledgeChunksRefs = false, cuadernoDocumentosRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (knowledgeChunksRefs) db.knowledgeChunks,
                if (cuadernoDocumentosRefs) db.cuadernoDocumentos
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (knowledgeChunksRefs)
                    await $_getPrefetchedData<DocumentEntry, $DocumentsTable,
                            KnowledgeChunkEntry>(
                        currentTable: table,
                        referencedTable: $$DocumentsTableReferences
                            ._knowledgeChunksRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$DocumentsTableReferences(db, table, p0)
                                .knowledgeChunksRefs,
                        referencedItemsForCurrentItem:
                            (item, referencedItems) => referencedItems
                                .where((e) => e.documentId == item.id),
                        typedResults: items),
                  if (cuadernoDocumentosRefs)
                    await $_getPrefetchedData<DocumentEntry, $DocumentsTable,
                            CuadernoDocumentoEntry>(
                        currentTable: table,
                        referencedTable: $$DocumentsTableReferences
                            ._cuadernoDocumentosRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$DocumentsTableReferences(db, table, p0)
                                .cuadernoDocumentosRefs,
                        referencedItemsForCurrentItem:
                            (item, referencedItems) => referencedItems
                                .where((e) => e.documentId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$DocumentsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $DocumentsTable,
    DocumentEntry,
    $$DocumentsTableFilterComposer,
    $$DocumentsTableOrderingComposer,
    $$DocumentsTableAnnotationComposer,
    $$DocumentsTableCreateCompanionBuilder,
    $$DocumentsTableUpdateCompanionBuilder,
    (DocumentEntry, $$DocumentsTableReferences),
    DocumentEntry,
    PrefetchHooks Function(
        {bool knowledgeChunksRefs, bool cuadernoDocumentosRefs})>;
typedef $$KnowledgeChunksTableCreateCompanionBuilder = KnowledgeChunksCompanion
    Function({
  required String id,
  required String documentId,
  required String documentName,
  required String content,
  required int chunkIndex,
  required String embedding,
  Value<String?> categoria,
  Value<String?> metadata,
  Value<String> searchText,
  Value<int> rowid,
});
typedef $$KnowledgeChunksTableUpdateCompanionBuilder = KnowledgeChunksCompanion
    Function({
  Value<String> id,
  Value<String> documentId,
  Value<String> documentName,
  Value<String> content,
  Value<int> chunkIndex,
  Value<String> embedding,
  Value<String?> categoria,
  Value<String?> metadata,
  Value<String> searchText,
  Value<int> rowid,
});

final class $$KnowledgeChunksTableReferences extends BaseReferences<
    _$AppDatabase, $KnowledgeChunksTable, KnowledgeChunkEntry> {
  $$KnowledgeChunksTableReferences(
      super.$_db, super.$_table, super.$_typedResult);

  static $DocumentsTable _documentIdTable(_$AppDatabase db) =>
      db.documents.createAlias(
          $_aliasNameGenerator(db.knowledgeChunks.documentId, db.documents.id));

  $$DocumentsTableProcessedTableManager get documentId {
    final $_column = $_itemColumn<String>('document_id')!;

    final manager = $$DocumentsTableTableManager($_db, $_db.documents)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_documentIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$KnowledgeChunksTableFilterComposer
    extends Composer<_$AppDatabase, $KnowledgeChunksTable> {
  $$KnowledgeChunksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get documentName => $composableBuilder(
      column: $table.documentName, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get content => $composableBuilder(
      column: $table.content, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get chunkIndex => $composableBuilder(
      column: $table.chunkIndex, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get embedding => $composableBuilder(
      column: $table.embedding, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get categoria => $composableBuilder(
      column: $table.categoria, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get metadata => $composableBuilder(
      column: $table.metadata, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get searchText => $composableBuilder(
      column: $table.searchText, builder: (column) => ColumnFilters(column));

  $$DocumentsTableFilterComposer get documentId {
    final $$DocumentsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.documentId,
        referencedTable: $db.documents,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DocumentsTableFilterComposer(
              $db: $db,
              $table: $db.documents,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$KnowledgeChunksTableOrderingComposer
    extends Composer<_$AppDatabase, $KnowledgeChunksTable> {
  $$KnowledgeChunksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get documentName => $composableBuilder(
      column: $table.documentName,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get content => $composableBuilder(
      column: $table.content, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get chunkIndex => $composableBuilder(
      column: $table.chunkIndex, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get embedding => $composableBuilder(
      column: $table.embedding, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get categoria => $composableBuilder(
      column: $table.categoria, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get metadata => $composableBuilder(
      column: $table.metadata, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get searchText => $composableBuilder(
      column: $table.searchText, builder: (column) => ColumnOrderings(column));

  $$DocumentsTableOrderingComposer get documentId {
    final $$DocumentsTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.documentId,
        referencedTable: $db.documents,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DocumentsTableOrderingComposer(
              $db: $db,
              $table: $db.documents,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$KnowledgeChunksTableAnnotationComposer
    extends Composer<_$AppDatabase, $KnowledgeChunksTable> {
  $$KnowledgeChunksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get documentName => $composableBuilder(
      column: $table.documentName, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<int> get chunkIndex => $composableBuilder(
      column: $table.chunkIndex, builder: (column) => column);

  GeneratedColumn<String> get embedding =>
      $composableBuilder(column: $table.embedding, builder: (column) => column);

  GeneratedColumn<String> get categoria =>
      $composableBuilder(column: $table.categoria, builder: (column) => column);

  GeneratedColumn<String> get metadata =>
      $composableBuilder(column: $table.metadata, builder: (column) => column);

  GeneratedColumn<String> get searchText => $composableBuilder(
      column: $table.searchText, builder: (column) => column);

  $$DocumentsTableAnnotationComposer get documentId {
    final $$DocumentsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.documentId,
        referencedTable: $db.documents,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DocumentsTableAnnotationComposer(
              $db: $db,
              $table: $db.documents,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$KnowledgeChunksTableTableManager extends RootTableManager<
    _$AppDatabase,
    $KnowledgeChunksTable,
    KnowledgeChunkEntry,
    $$KnowledgeChunksTableFilterComposer,
    $$KnowledgeChunksTableOrderingComposer,
    $$KnowledgeChunksTableAnnotationComposer,
    $$KnowledgeChunksTableCreateCompanionBuilder,
    $$KnowledgeChunksTableUpdateCompanionBuilder,
    (KnowledgeChunkEntry, $$KnowledgeChunksTableReferences),
    KnowledgeChunkEntry,
    PrefetchHooks Function({bool documentId})> {
  $$KnowledgeChunksTableTableManager(
      _$AppDatabase db, $KnowledgeChunksTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$KnowledgeChunksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$KnowledgeChunksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$KnowledgeChunksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> documentId = const Value.absent(),
            Value<String> documentName = const Value.absent(),
            Value<String> content = const Value.absent(),
            Value<int> chunkIndex = const Value.absent(),
            Value<String> embedding = const Value.absent(),
            Value<String?> categoria = const Value.absent(),
            Value<String?> metadata = const Value.absent(),
            Value<String> searchText = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              KnowledgeChunksCompanion(
            id: id,
            documentId: documentId,
            documentName: documentName,
            content: content,
            chunkIndex: chunkIndex,
            embedding: embedding,
            categoria: categoria,
            metadata: metadata,
            searchText: searchText,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String id,
            required String documentId,
            required String documentName,
            required String content,
            required int chunkIndex,
            required String embedding,
            Value<String?> categoria = const Value.absent(),
            Value<String?> metadata = const Value.absent(),
            Value<String> searchText = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              KnowledgeChunksCompanion.insert(
            id: id,
            documentId: documentId,
            documentName: documentName,
            content: content,
            chunkIndex: chunkIndex,
            embedding: embedding,
            categoria: categoria,
            metadata: metadata,
            searchText: searchText,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$KnowledgeChunksTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({documentId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (documentId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.documentId,
                    referencedTable:
                        $$KnowledgeChunksTableReferences._documentIdTable(db),
                    referencedColumn: $$KnowledgeChunksTableReferences
                        ._documentIdTable(db)
                        .id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$KnowledgeChunksTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $KnowledgeChunksTable,
    KnowledgeChunkEntry,
    $$KnowledgeChunksTableFilterComposer,
    $$KnowledgeChunksTableOrderingComposer,
    $$KnowledgeChunksTableAnnotationComposer,
    $$KnowledgeChunksTableCreateCompanionBuilder,
    $$KnowledgeChunksTableUpdateCompanionBuilder,
    (KnowledgeChunkEntry, $$KnowledgeChunksTableReferences),
    KnowledgeChunkEntry,
    PrefetchHooks Function({bool documentId})>;
typedef $$CuadernosTableCreateCompanionBuilder = CuadernosCompanion Function({
  required String id,
  required String nombre,
  required DateTime creado,
  required DateTime actualizado,
  Value<int> rowid,
});
typedef $$CuadernosTableUpdateCompanionBuilder = CuadernosCompanion Function({
  Value<String> id,
  Value<String> nombre,
  Value<DateTime> creado,
  Value<DateTime> actualizado,
  Value<int> rowid,
});

final class $$CuadernosTableReferences
    extends BaseReferences<_$AppDatabase, $CuadernosTable, CuadernoEntry> {
  $$CuadernosTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$CuadernoDocumentosTable,
      List<CuadernoDocumentoEntry>> _cuadernoDocumentosRefsTable(
          _$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.cuadernoDocumentos,
          aliasName: $_aliasNameGenerator(
              db.cuadernos.id, db.cuadernoDocumentos.cuadernoId));

  $$CuadernoDocumentosTableProcessedTableManager get cuadernoDocumentosRefs {
    final manager = $$CuadernoDocumentosTableTableManager(
            $_db, $_db.cuadernoDocumentos)
        .filter((f) => f.cuadernoId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache =
        $_typedResult.readTableOrNull(_cuadernoDocumentosRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$CuadernosTableFilterComposer
    extends Composer<_$AppDatabase, $CuadernosTable> {
  $$CuadernosTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get nombre => $composableBuilder(
      column: $table.nombre, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get creado => $composableBuilder(
      column: $table.creado, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get actualizado => $composableBuilder(
      column: $table.actualizado, builder: (column) => ColumnFilters(column));

  Expression<bool> cuadernoDocumentosRefs(
      Expression<bool> Function($$CuadernoDocumentosTableFilterComposer f) f) {
    final $$CuadernoDocumentosTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.cuadernoDocumentos,
        getReferencedColumn: (t) => t.cuadernoId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$CuadernoDocumentosTableFilterComposer(
              $db: $db,
              $table: $db.cuadernoDocumentos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$CuadernosTableOrderingComposer
    extends Composer<_$AppDatabase, $CuadernosTable> {
  $$CuadernosTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get nombre => $composableBuilder(
      column: $table.nombre, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get creado => $composableBuilder(
      column: $table.creado, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get actualizado => $composableBuilder(
      column: $table.actualizado, builder: (column) => ColumnOrderings(column));
}

class $$CuadernosTableAnnotationComposer
    extends Composer<_$AppDatabase, $CuadernosTable> {
  $$CuadernosTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get nombre =>
      $composableBuilder(column: $table.nombre, builder: (column) => column);

  GeneratedColumn<DateTime> get creado =>
      $composableBuilder(column: $table.creado, builder: (column) => column);

  GeneratedColumn<DateTime> get actualizado => $composableBuilder(
      column: $table.actualizado, builder: (column) => column);

  Expression<T> cuadernoDocumentosRefs<T extends Object>(
      Expression<T> Function($$CuadernoDocumentosTableAnnotationComposer a) f) {
    final $$CuadernoDocumentosTableAnnotationComposer composer =
        $composerBuilder(
            composer: this,
            getCurrentColumn: (t) => t.id,
            referencedTable: $db.cuadernoDocumentos,
            getReferencedColumn: (t) => t.cuadernoId,
            builder: (joinBuilder,
                    {$addJoinBuilderToRootComposer,
                    $removeJoinBuilderFromRootComposer}) =>
                $$CuadernoDocumentosTableAnnotationComposer(
                  $db: $db,
                  $table: $db.cuadernoDocumentos,
                  $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                  joinBuilder: joinBuilder,
                  $removeJoinBuilderFromRootComposer:
                      $removeJoinBuilderFromRootComposer,
                ));
    return f(composer);
  }
}

class $$CuadernosTableTableManager extends RootTableManager<
    _$AppDatabase,
    $CuadernosTable,
    CuadernoEntry,
    $$CuadernosTableFilterComposer,
    $$CuadernosTableOrderingComposer,
    $$CuadernosTableAnnotationComposer,
    $$CuadernosTableCreateCompanionBuilder,
    $$CuadernosTableUpdateCompanionBuilder,
    (CuadernoEntry, $$CuadernosTableReferences),
    CuadernoEntry,
    PrefetchHooks Function({bool cuadernoDocumentosRefs})> {
  $$CuadernosTableTableManager(_$AppDatabase db, $CuadernosTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CuadernosTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CuadernosTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CuadernosTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> nombre = const Value.absent(),
            Value<DateTime> creado = const Value.absent(),
            Value<DateTime> actualizado = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              CuadernosCompanion(
            id: id,
            nombre: nombre,
            creado: creado,
            actualizado: actualizado,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String id,
            required String nombre,
            required DateTime creado,
            required DateTime actualizado,
            Value<int> rowid = const Value.absent(),
          }) =>
              CuadernosCompanion.insert(
            id: id,
            nombre: nombre,
            creado: creado,
            actualizado: actualizado,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$CuadernosTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({cuadernoDocumentosRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (cuadernoDocumentosRefs) db.cuadernoDocumentos
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (cuadernoDocumentosRefs)
                    await $_getPrefetchedData<CuadernoEntry, $CuadernosTable,
                            CuadernoDocumentoEntry>(
                        currentTable: table,
                        referencedTable: $$CuadernosTableReferences
                            ._cuadernoDocumentosRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$CuadernosTableReferences(db, table, p0)
                                .cuadernoDocumentosRefs,
                        referencedItemsForCurrentItem:
                            (item, referencedItems) => referencedItems
                                .where((e) => e.cuadernoId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$CuadernosTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $CuadernosTable,
    CuadernoEntry,
    $$CuadernosTableFilterComposer,
    $$CuadernosTableOrderingComposer,
    $$CuadernosTableAnnotationComposer,
    $$CuadernosTableCreateCompanionBuilder,
    $$CuadernosTableUpdateCompanionBuilder,
    (CuadernoEntry, $$CuadernosTableReferences),
    CuadernoEntry,
    PrefetchHooks Function({bool cuadernoDocumentosRefs})>;
typedef $$CuadernoDocumentosTableCreateCompanionBuilder
    = CuadernoDocumentosCompanion Function({
  required String cuadernoId,
  required String documentId,
  Value<bool> activa,
  Value<int> rowid,
});
typedef $$CuadernoDocumentosTableUpdateCompanionBuilder
    = CuadernoDocumentosCompanion Function({
  Value<String> cuadernoId,
  Value<String> documentId,
  Value<bool> activa,
  Value<int> rowid,
});

final class $$CuadernoDocumentosTableReferences extends BaseReferences<
    _$AppDatabase, $CuadernoDocumentosTable, CuadernoDocumentoEntry> {
  $$CuadernoDocumentosTableReferences(
      super.$_db, super.$_table, super.$_typedResult);

  static $CuadernosTable _cuadernoIdTable(_$AppDatabase db) =>
      db.cuadernos.createAlias($_aliasNameGenerator(
          db.cuadernoDocumentos.cuadernoId, db.cuadernos.id));

  $$CuadernosTableProcessedTableManager get cuadernoId {
    final $_column = $_itemColumn<String>('cuaderno_id')!;

    final manager = $$CuadernosTableTableManager($_db, $_db.cuadernos)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_cuadernoIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }

  static $DocumentsTable _documentIdTable(_$AppDatabase db) =>
      db.documents.createAlias($_aliasNameGenerator(
          db.cuadernoDocumentos.documentId, db.documents.id));

  $$DocumentsTableProcessedTableManager get documentId {
    final $_column = $_itemColumn<String>('document_id')!;

    final manager = $$DocumentsTableTableManager($_db, $_db.documents)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_documentIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$CuadernoDocumentosTableFilterComposer
    extends Composer<_$AppDatabase, $CuadernoDocumentosTable> {
  $$CuadernoDocumentosTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<bool> get activa => $composableBuilder(
      column: $table.activa, builder: (column) => ColumnFilters(column));

  $$CuadernosTableFilterComposer get cuadernoId {
    final $$CuadernosTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.cuadernoId,
        referencedTable: $db.cuadernos,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$CuadernosTableFilterComposer(
              $db: $db,
              $table: $db.cuadernos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$DocumentsTableFilterComposer get documentId {
    final $$DocumentsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.documentId,
        referencedTable: $db.documents,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DocumentsTableFilterComposer(
              $db: $db,
              $table: $db.documents,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$CuadernoDocumentosTableOrderingComposer
    extends Composer<_$AppDatabase, $CuadernoDocumentosTable> {
  $$CuadernoDocumentosTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<bool> get activa => $composableBuilder(
      column: $table.activa, builder: (column) => ColumnOrderings(column));

  $$CuadernosTableOrderingComposer get cuadernoId {
    final $$CuadernosTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.cuadernoId,
        referencedTable: $db.cuadernos,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$CuadernosTableOrderingComposer(
              $db: $db,
              $table: $db.cuadernos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$DocumentsTableOrderingComposer get documentId {
    final $$DocumentsTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.documentId,
        referencedTable: $db.documents,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DocumentsTableOrderingComposer(
              $db: $db,
              $table: $db.documents,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$CuadernoDocumentosTableAnnotationComposer
    extends Composer<_$AppDatabase, $CuadernoDocumentosTable> {
  $$CuadernoDocumentosTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<bool> get activa =>
      $composableBuilder(column: $table.activa, builder: (column) => column);

  $$CuadernosTableAnnotationComposer get cuadernoId {
    final $$CuadernosTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.cuadernoId,
        referencedTable: $db.cuadernos,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$CuadernosTableAnnotationComposer(
              $db: $db,
              $table: $db.cuadernos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$DocumentsTableAnnotationComposer get documentId {
    final $$DocumentsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.documentId,
        referencedTable: $db.documents,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DocumentsTableAnnotationComposer(
              $db: $db,
              $table: $db.documents,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$CuadernoDocumentosTableTableManager extends RootTableManager<
    _$AppDatabase,
    $CuadernoDocumentosTable,
    CuadernoDocumentoEntry,
    $$CuadernoDocumentosTableFilterComposer,
    $$CuadernoDocumentosTableOrderingComposer,
    $$CuadernoDocumentosTableAnnotationComposer,
    $$CuadernoDocumentosTableCreateCompanionBuilder,
    $$CuadernoDocumentosTableUpdateCompanionBuilder,
    (CuadernoDocumentoEntry, $$CuadernoDocumentosTableReferences),
    CuadernoDocumentoEntry,
    PrefetchHooks Function({bool cuadernoId, bool documentId})> {
  $$CuadernoDocumentosTableTableManager(
      _$AppDatabase db, $CuadernoDocumentosTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CuadernoDocumentosTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CuadernoDocumentosTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CuadernoDocumentosTableAnnotationComposer(
                  $db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> cuadernoId = const Value.absent(),
            Value<String> documentId = const Value.absent(),
            Value<bool> activa = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              CuadernoDocumentosCompanion(
            cuadernoId: cuadernoId,
            documentId: documentId,
            activa: activa,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String cuadernoId,
            required String documentId,
            Value<bool> activa = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              CuadernoDocumentosCompanion.insert(
            cuadernoId: cuadernoId,
            documentId: documentId,
            activa: activa,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$CuadernoDocumentosTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({cuadernoId = false, documentId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (cuadernoId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.cuadernoId,
                    referencedTable: $$CuadernoDocumentosTableReferences
                        ._cuadernoIdTable(db),
                    referencedColumn: $$CuadernoDocumentosTableReferences
                        ._cuadernoIdTable(db)
                        .id,
                  ) as T;
                }
                if (documentId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.documentId,
                    referencedTable: $$CuadernoDocumentosTableReferences
                        ._documentIdTable(db),
                    referencedColumn: $$CuadernoDocumentosTableReferences
                        ._documentIdTable(db)
                        .id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$CuadernoDocumentosTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $CuadernoDocumentosTable,
    CuadernoDocumentoEntry,
    $$CuadernoDocumentosTableFilterComposer,
    $$CuadernoDocumentosTableOrderingComposer,
    $$CuadernoDocumentosTableAnnotationComposer,
    $$CuadernoDocumentosTableCreateCompanionBuilder,
    $$CuadernoDocumentosTableUpdateCompanionBuilder,
    (CuadernoDocumentoEntry, $$CuadernoDocumentosTableReferences),
    CuadernoDocumentoEntry,
    PrefetchHooks Function({bool cuadernoId, bool documentId})>;
typedef $$AuditLogsTableCreateCompanionBuilder = AuditLogsCompanion Function({
  required String id,
  required String messageId,
  required String userQuery,
  required String aiResponse,
  required String modelUsed,
  Value<String?> ragChunksIds,
  required DateTime timestamp,
  Value<int> rowid,
});
typedef $$AuditLogsTableUpdateCompanionBuilder = AuditLogsCompanion Function({
  Value<String> id,
  Value<String> messageId,
  Value<String> userQuery,
  Value<String> aiResponse,
  Value<String> modelUsed,
  Value<String?> ragChunksIds,
  Value<DateTime> timestamp,
  Value<int> rowid,
});

final class $$AuditLogsTableReferences
    extends BaseReferences<_$AppDatabase, $AuditLogsTable, AuditLogEntry> {
  $$AuditLogsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $MessagesTable _messageIdTable(_$AppDatabase db) =>
      db.messages.createAlias(
          $_aliasNameGenerator(db.auditLogs.messageId, db.messages.id));

  $$MessagesTableProcessedTableManager get messageId {
    final $_column = $_itemColumn<String>('message_id')!;

    final manager = $$MessagesTableTableManager($_db, $_db.messages)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_messageIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$AuditLogsTableFilterComposer
    extends Composer<_$AppDatabase, $AuditLogsTable> {
  $$AuditLogsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get userQuery => $composableBuilder(
      column: $table.userQuery, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get aiResponse => $composableBuilder(
      column: $table.aiResponse, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get modelUsed => $composableBuilder(
      column: $table.modelUsed, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get ragChunksIds => $composableBuilder(
      column: $table.ragChunksIds, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get timestamp => $composableBuilder(
      column: $table.timestamp, builder: (column) => ColumnFilters(column));

  $$MessagesTableFilterComposer get messageId {
    final $$MessagesTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.messageId,
        referencedTable: $db.messages,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$MessagesTableFilterComposer(
              $db: $db,
              $table: $db.messages,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$AuditLogsTableOrderingComposer
    extends Composer<_$AppDatabase, $AuditLogsTable> {
  $$AuditLogsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get userQuery => $composableBuilder(
      column: $table.userQuery, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get aiResponse => $composableBuilder(
      column: $table.aiResponse, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get modelUsed => $composableBuilder(
      column: $table.modelUsed, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get ragChunksIds => $composableBuilder(
      column: $table.ragChunksIds,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get timestamp => $composableBuilder(
      column: $table.timestamp, builder: (column) => ColumnOrderings(column));

  $$MessagesTableOrderingComposer get messageId {
    final $$MessagesTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.messageId,
        referencedTable: $db.messages,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$MessagesTableOrderingComposer(
              $db: $db,
              $table: $db.messages,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$AuditLogsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AuditLogsTable> {
  $$AuditLogsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get userQuery =>
      $composableBuilder(column: $table.userQuery, builder: (column) => column);

  GeneratedColumn<String> get aiResponse => $composableBuilder(
      column: $table.aiResponse, builder: (column) => column);

  GeneratedColumn<String> get modelUsed =>
      $composableBuilder(column: $table.modelUsed, builder: (column) => column);

  GeneratedColumn<String> get ragChunksIds => $composableBuilder(
      column: $table.ragChunksIds, builder: (column) => column);

  GeneratedColumn<DateTime> get timestamp =>
      $composableBuilder(column: $table.timestamp, builder: (column) => column);

  $$MessagesTableAnnotationComposer get messageId {
    final $$MessagesTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.messageId,
        referencedTable: $db.messages,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$MessagesTableAnnotationComposer(
              $db: $db,
              $table: $db.messages,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$AuditLogsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $AuditLogsTable,
    AuditLogEntry,
    $$AuditLogsTableFilterComposer,
    $$AuditLogsTableOrderingComposer,
    $$AuditLogsTableAnnotationComposer,
    $$AuditLogsTableCreateCompanionBuilder,
    $$AuditLogsTableUpdateCompanionBuilder,
    (AuditLogEntry, $$AuditLogsTableReferences),
    AuditLogEntry,
    PrefetchHooks Function({bool messageId})> {
  $$AuditLogsTableTableManager(_$AppDatabase db, $AuditLogsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AuditLogsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AuditLogsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AuditLogsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> messageId = const Value.absent(),
            Value<String> userQuery = const Value.absent(),
            Value<String> aiResponse = const Value.absent(),
            Value<String> modelUsed = const Value.absent(),
            Value<String?> ragChunksIds = const Value.absent(),
            Value<DateTime> timestamp = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              AuditLogsCompanion(
            id: id,
            messageId: messageId,
            userQuery: userQuery,
            aiResponse: aiResponse,
            modelUsed: modelUsed,
            ragChunksIds: ragChunksIds,
            timestamp: timestamp,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String id,
            required String messageId,
            required String userQuery,
            required String aiResponse,
            required String modelUsed,
            Value<String?> ragChunksIds = const Value.absent(),
            required DateTime timestamp,
            Value<int> rowid = const Value.absent(),
          }) =>
              AuditLogsCompanion.insert(
            id: id,
            messageId: messageId,
            userQuery: userQuery,
            aiResponse: aiResponse,
            modelUsed: modelUsed,
            ragChunksIds: ragChunksIds,
            timestamp: timestamp,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$AuditLogsTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({messageId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (messageId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.messageId,
                    referencedTable:
                        $$AuditLogsTableReferences._messageIdTable(db),
                    referencedColumn:
                        $$AuditLogsTableReferences._messageIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$AuditLogsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $AuditLogsTable,
    AuditLogEntry,
    $$AuditLogsTableFilterComposer,
    $$AuditLogsTableOrderingComposer,
    $$AuditLogsTableAnnotationComposer,
    $$AuditLogsTableCreateCompanionBuilder,
    $$AuditLogsTableUpdateCompanionBuilder,
    (AuditLogEntry, $$AuditLogsTableReferences),
    AuditLogEntry,
    PrefetchHooks Function({bool messageId})>;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ConversationsTableTableManager get conversations =>
      $$ConversationsTableTableManager(_db, _db.conversations);
  $$MessagesTableTableManager get messages =>
      $$MessagesTableTableManager(_db, _db.messages);
  $$DocumentsTableTableManager get documents =>
      $$DocumentsTableTableManager(_db, _db.documents);
  $$KnowledgeChunksTableTableManager get knowledgeChunks =>
      $$KnowledgeChunksTableTableManager(_db, _db.knowledgeChunks);
  $$CuadernosTableTableManager get cuadernos =>
      $$CuadernosTableTableManager(_db, _db.cuadernos);
  $$CuadernoDocumentosTableTableManager get cuadernoDocumentos =>
      $$CuadernoDocumentosTableTableManager(_db, _db.cuadernoDocumentos);
  $$AuditLogsTableTableManager get auditLogs =>
      $$AuditLogsTableTableManager(_db, _db.auditLogs);
}
