//
//  Item.swift
//  PuzzleTales
//
//  Created by 颜松柏 on 2026/8/11.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
