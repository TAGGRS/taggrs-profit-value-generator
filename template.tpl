___TERMS_OF_SERVICE___

By creating or modifying this file you agree to Google Tag Manager's Community
Template Gallery Developer Terms of Service available at
https://developers.google.com/tag-manager/gallery-tos (or such other URL as
Google may provide), as modified from time to time.

___INFO___

{
  "type": "MACRO",
  "id": "cvt_temp_public_id",
  "version": 1,
  "securityGroups": [],
  "displayName": "TAGGRS - POAS Value Generator",
  "categories": ["CONVERSIONS", "ADVERTISING"],
  "description": "Returns product level profit values from the connected product feed trough TAGGRS. Used as the value input for POAS based reporting and bidding.",
  "containerContexts": [
    "SERVER"
  ]
}


___TEMPLATE_PARAMETERS___

[
  {
    "type": "TEXT",
    "name": "productId",
    "displayName": "Product ID",
    "simpleValueType": true,
    "help": "Enter your TAGGRS Product ID",
    "valueValidators": [
      {
        "type": "NON_EMPTY"
      }
    ]
  },
  {
    "type": "TEXT",
    "name": "secret",
    "displayName": "API Secret",
    "simpleValueType": true,
    "valueValidators": [
      {
        "type": "NON_EMPTY"
      }
    ]
  },
  {
    "type": "TEXT",
    "name": "eventNames",
    "displayName": "Event names",
    "simpleValueType": true,
    "defaultValue": "purchase",
    "help": "Comma separated list of event names to calculate the profit value on, e.g. purchase, add_to_cart. Returns undefined for all other events.",
    "valueValidators": [
      {
        "type": "NON_EMPTY"
      }
    ]
  },
  {
    "type": "GROUP",
    "name": "group1",
    "displayName": "Ecommerce Data",
    "groupStyle": "ZIPPY_CLOSED",
    "subParams": [
      {
        "type": "TEXT",
        "name": "items",
        "displayName": "Items",
        "simpleValueType": true
      },
      {
        "type": "TEXT",
        "name": "itemIdKey",
        "displayName": "Item ID property",
        "simpleValueType": true,
        "defaultValue": "item_id",
        "help": "The property of each item that is sent as item_id. Change this when the ID in your items array differs from the ID in your product feed, e.g. sku or item_variant. Items without this property fall back to item_id. Defaults to item_id."
      },
      {
        "type": "TEXT",
        "name": "currency",
        "displayName": "Currency",
        "simpleValueType": true
      },
      {
        "type": "TEXT",
        "name": "transaction_id",
        "displayName": "Transaction ID",
        "simpleValueType": true
      },
      {
        "type": "TEXT",
        "name": "value",
        "displayName": "Order Value",
        "simpleValueType": true
      }
    ]
  }
]


___SANDBOXED_JS_FOR_SERVER___

const sendHttpRequest = require('sendHttpRequest');
const encodeUriComponent = require('encodeUriComponent');
const getEventData = require('getEventData');
const JSON = require('JSON');
const logToConsole = require('logToConsole');
const getType = require('getType');
const makeNumber = require('makeNumber');
const makeString = require('makeString');
const Math = require('Math');

const baseUrl = 'https://connect.taggrs.io';

// ---- UI fields -------------------------------------------------------------
const rawProductId = data.productId;
const secret = data.secret;
const returnValue = data.returnValue || 'profit';

// ---- Event filter ----------------------------------------------------------
// Only calculate on the configured event names, defaults to purchase.
const eventName = getEventData('event_name');
const eventNames = (data.eventNames || 'purchase').split(',').map(name => name.trim());

if (eventNames.indexOf(eventName) === -1) {
  return undefined;
}

if (!rawProductId || !secret) {
  logToConsole('TAGGRS - Error: Product ID or Secret is missing.');
  return undefined;
}

// ---- Collect the items -----------------------------------------------------
// Priority: explicit UI field > items from the incoming event data.
let rawItems = data.items;

if (getType(rawItems) === 'string') {
  rawItems = JSON.parse(rawItems);
}
if (getType(rawItems) !== 'array') {
  rawItems = getEventData('items');
}
if (getType(rawItems) !== 'array' || rawItems.length === 0) {
  logToConsole('TAGGRS - Error: No items found to send.');
  return undefined;
}

// The item property sent as item_id, for when the ID in the items array
// differs from the ID in the product feed. Items without that property fall
// back to item_id, so they still show up in unmatched_item_ids.
const itemIdKey = makeString(data.itemIdKey || 'item_id').trim() || 'item_id';
let fallbackCount = 0;

const items = [];
for (let i = 0; i < rawItems.length; i++) {
  const src = rawItems[i];

  if (getType(src) === 'object') {
    const mappedId = src[itemIdKey];
    const itemId = mappedId || src.item_id || src.id || src.sku;

    if (!mappedId && itemId) {
      fallbackCount++;
    }

    if (itemId) {
      const price = makeNumber(src.price);
      const quantity = makeNumber(src.quantity);

      items.push({
        item_id: makeString(itemId),
        item_name: src.item_name || src.name,
        // NaN !== NaN, so this falls back cleanly on missing or invalid values
        price: price === price ? price : 0,
        quantity: quantity === quantity ? quantity : 1
      });
    }
  }
}

if (items.length === 0) {
  logToConsole('TAGGRS - Error: Items array contained no usable item_id values.');
  return undefined;
}

if (itemIdKey !== 'item_id' && fallbackCount > 0) {
  logToConsole('TAGGRS - Warning: ' + fallbackCount + ' item(s) have no "' + itemIdKey + '" property, fell back to item_id.');
}

// ---- Build the payload -----------------------------------------------------
// IDs are sent as strings, the API rejects numeric values.
const transactionId = data.transaction_id || getEventData('transaction_id');

const payload = {
  event_name: eventName,
  currency: data.currency || getEventData('currency') || 'EUR',
  transaction_id: transactionId ? makeString(transactionId) : undefined,
  value: data.value || getEventData('value') || 0,
  items: items
};

const productId = encodeUriComponent(rawProductId);
const url = baseUrl + '/v1/products/' + productId + '/ecommerce/profit-tracking/calculate';

const requestOptions = {
  method: 'POST',
  headers: {
    'X-Secret': secret,
    'Content-Type': 'application/json'
  },
  timeout: 5000
};

logToConsole('TAGGRS - Sending ' + items.length + ' item(s) for product ' + rawProductId);

// ---- Single request --------------------------------------------------------
return sendHttpRequest(url, requestOptions, JSON.stringify(payload)).then(response => {
  if (response.statusCode < 200 || response.statusCode >= 300) {
    logToConsole('TAGGRS - Error (Status: ' + response.statusCode + '): ' + response.body);
    return undefined;
  }

  const body = JSON.parse(response.body);

  if (getType(body) !== 'object') {
    logToConsole('TAGGRS - Error: Could not parse response body.');
    return undefined;
  }

  logToConsole('TAGGRS - Response received:', body);

  // Whole response object
  if (returnValue === 'raw_feed_data') {
    return body;
  }

  // Per item detail: [{item_id, matched, unit_profit, line_profit, components}, ...]
  if (returnValue === 'items') {
    return body.items;
  }

  if (returnValue === 'unmatched_item_ids') {
    return body.unmatched_item_ids;
  }

  // Everything else comes from totals:
  // profit | item_count | matched_count | unmatched_count | quantity
  const totals = body.totals;

  if (getType(totals) !== 'object') {
    logToConsole('TAGGRS - Error: No totals object in response.');
    return undefined;
  }

  const value = totals[returnValue];

  if (getType(value) !== 'number') {
    logToConsole('TAGGRS - Error: "' + returnValue + '" not found in totals.');
    return undefined;
  }

  const rounded = Math.round(value * 100) / 100;
  logToConsole('TAGGRS - Returning ' + returnValue + ':', rounded);
  return rounded;
}).catch(error => {
  logToConsole('TAGGRS - Network error:', error);
  return undefined;
});


___SERVER_PERMISSIONS___

[
  {
    "instance": {
      "key": {
        "publicId": "send_http",
        "versionId": "1"
      },
      "param": [
        {
          "key": "allowedUrls",
          "value": {
            "type": 1,
            "string": "specific"
          }
        },
        {
          "key": "urls",
          "value": {
            "type": 2,
            "listItem": [
              {
                "type": 1,
                "string": "https://connect.taggrs.io/*"
              }
            ]
          }
        }
      ]
    },
    "clientAnnotations": {
      "isEditedByUser": true
    },
    "isRequired": true
  },
  {
    "instance": {
      "key": {
        "publicId": "logging",
        "versionId": "1"
      },
      "param": [
        {
          "key": "environments",
          "value": {
            "type": 1,
            "string": "debug"
          }
        }
      ]
    },
    "clientAnnotations": {
      "isEditedByUser": true
    },
    "isRequired": true
  },
  {
    "instance": {
      "key": {
        "publicId": "read_event_data",
        "versionId": "1"
      },
      "param": [
        {
          "key": "keyPatterns",
          "value": {
            "type": 2,
            "listItem": [
              {
                "type": 1,
                "string": "currency"
              },
              {
                "type": 1,
                "string": "transaction_id"
              },
              {
                "type": 1,
                "string": "items"
              },
              {
                "type": 1,
                "string": "event_name"
              },
              {
                "type": 1,
                "string": "value"
              }
            ]
          }
        },
        {
          "key": "eventDataAccess",
          "value": {
            "type": 1,
            "string": "specific"
          }
        }
      ]
    },
    "clientAnnotations": {
      "isEditedByUser": true
    },
    "isRequired": true
  }
]


___TESTS___

scenarios:
- name: Default sends item_id unchanged
  code: |-
    runCode(mockData);

    assertApi('sendHttpRequest').wasCalled();
    assertThat(requestUrl).isEqualTo('https://connect.taggrs.io/v1/products/TEST123/ecommerce/profit-tracking/calculate');
    assertThat(sentItemIds()).isEqualTo(['SKU-1', 'SKU-2', '42']);
    assertThat(requestBody.transaction_id).isEqualTo('1001');
- name: Variables without the setting behave like item_id
  code: |-
    mockData.itemIdKey = undefined;

    runCode(mockData);

    assertThat(sentItemIds()).isEqualTo(['SKU-1', 'SKU-2', '42']);
- name: Blank Item ID property falls back to item_id
  code: |-
    mockData.itemIdKey = '   ';

    runCode(mockData);

    assertThat(sentItemIds()).isEqualTo(['SKU-1', 'SKU-2', '42']);
- name: Custom property is sent as item_id, missing ones fall back
  code: |-
    mockData.itemIdKey = 'item_variant';

    runCode(mockData);

    assertThat(sentItemIds()).isEqualTo(['VAR-1', 'SKU-2', 'VAR-3', '42']);
    assertApi('logToConsole').wasCalledWith('TAGGRS - Warning: 2 item(s) have no "item_variant" property, fell back to item_id.');
- name: Numeric custom property is sent as a string
  code: |-
    mockData.itemIdKey = 'feed_id';
    eventData.items = [{feed_id: 777, item_id: 'SKU-1', price: 3}];

    runCode(mockData);

    assertThat(sentItemIds()).isEqualTo(['777']);
- name: Other events return undefined without a request
  code: |-
    eventData.event_name = 'page_view';

    const result = runCode(mockData);

    assertThat(result).isUndefined();
    assertApi('sendHttpRequest').wasNotCalled();
- name: Returns the rounded profit from the response
  code: |-
    return runCode(mockData).then((result) => {
      assertThat(result).isEqualTo(12.35);
    });
setup: |-
  const JSON = require('JSON');
  const Promise = require('Promise');

  const mockData = {
    productId: 'TEST123',
    secret: 'test-secret',
    eventNames: 'purchase',
    itemIdKey: 'item_id'
  };

  const eventData = {
    event_name: 'purchase',
    transaction_id: 1001,
    currency: 'EUR',
    value: 20,
    items: [
      {item_id: 'SKU-1', item_variant: 'VAR-1', price: 10, quantity: 2},
      {item_id: 'SKU-2', price: 5},
      {item_variant: 'VAR-3', price: 1},
      {id: 42, price: 1}
    ]
  };

  let requestUrl;
  let requestBody;

  mock('getEventData', (key) => eventData[key]);

  mock('sendHttpRequest', (url, options, body) => {
    requestUrl = url;
    requestBody = JSON.parse(body);
    return Promise.create((resolve) => {
      resolve({statusCode: 200, body: JSON.stringify({totals: {profit: 12.345}})});
    });
  });

  const sentItemIds = () => requestBody.items.map((item) => item.item_id);


___NOTES___

Created on 9/24/2026, 10:27:09 AM


