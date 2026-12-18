//
//  StreamManager.h
//  Moonlight
//
//  Created by Diego Waxemberg on 10/20/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "StreamConfiguration.h"
#import "Connection.h"

/// The stats overlay's numbers as separate values
@interface StreamStats : NSObject

@property (nonatomic) float fps;
@property (nonatomic) int latencyMs; // -1 when unknown
@property (nonatomic) float droppedPercent;
@property (nonatomic) int width;
@property (nonatomic) int height;
@property (nonatomic, copy) NSString* codec;

@end

@interface StreamManager : NSOperation

- (id) initWithConfig:(StreamConfiguration*)config renderView:(UIView*)view connectionCallbacks:(id<ConnectionCallbacks>)callback;

- (void) stopStream;

- (NSString*) getStatsOverlayText;

// nil until the first one-second window of stats is complete
- (StreamStats*) getStats;

@end
