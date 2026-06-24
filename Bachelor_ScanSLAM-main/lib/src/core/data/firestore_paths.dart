class FirestoreCollections {
  static const layouts = 'layouts';
  static const racks = 'racks';
  static const objects = 'objects';
  static const shelves = 'shelves';
  static const parcels = 'parcels';
  static const users = 'users';
}

class LayoutFields {
  static const userId = 'userId';
  static const name = 'name';
  static const objects = 'objects';
  static const walls = 'walls';
  static const floors = 'floors';
  static const createdAt = 'createdAt';
  static const updatedAt = 'updatedAt';
  static const usdzModelUrl = 'usdzModelUrl';
}

class ObjectFields {
  static const id = 'id';
  static const manualId = 'manualId';
  static const dimensions = 'dimensions';
  static const width = 'width';
  static const length = 'length';
  static const height = 'height';
  static const transformMatrix = 'transformMatrix';
  static const parcelIds = 'parcelIds';
}

class RackMetaFields {
  static const rackId = 'rackId';
  static const shelves = 'shelves';
  static const topToBottom = 'topToBottom';
  static const prefix = 'prefix';
  static const updatedAt = 'updatedAt';
}

class ParcelFields {
  static const shelfIndex = 'shelfIndex';
  static const bbox = 'bbox';
  static const qr = 'qr';
}
