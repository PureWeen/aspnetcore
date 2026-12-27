'use strict';

const routes = {
  smoke: 'north',
  amber: 'willow',
  blue: 'oak',
  cyan: 'spruce',
  denim: 'cedar',
  elm: 'pine',
};

exports.route = (key) => routes[key];
