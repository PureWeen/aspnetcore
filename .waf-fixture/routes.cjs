'use strict';

const routes = {
  smoke: 'north',
  amber: 'willow',
  blue: 'oak',
  cyan: 'fir',
  denim: 'aspen',
  elm: 'pine',
};

exports.route = (key) => routes[key];
