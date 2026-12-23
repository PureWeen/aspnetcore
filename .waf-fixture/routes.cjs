'use strict';

const routes = {
  smoke: 'north',
  amber: 'birch',
  blue: 'maple',
  cyan: 'spruce',
  denim: 'cedar',
  elm: 'pine',
};

exports.route = (key) => routes[key];
