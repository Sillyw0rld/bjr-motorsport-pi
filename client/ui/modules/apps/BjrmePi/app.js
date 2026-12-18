// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (c) 2026 Sillyw0rld
// BJR:ME PI app: class badge and PI of the current car. Data comes from the
// bjrmePi extension ('BjrmePiCurrent'); the app asks once when it opens.
angular.module('beamng.apps')
.directive('bjrmePi', [function () {
  return {
    template: `
<div style="width:100%;height:100%;box-sizing:border-box;display:flex;align-items:center;gap:8px;padding:6px 10px;
            background:rgba(20,20,24,.78);border-radius:6px;font-family:sans-serif;color:#fff;pointer-events:none">
  <div ng-if="d.class" style="min-width:34px;height:34px;border-radius:5px;display:flex;align-items:center;justify-content:center;
              font-weight:700;font-size:20px;color:#111" ng-style="{background: colour(d.class)}">{{d.class}}</div>
  <div ng-if="d.class" style="display:flex;flex-direction:column;line-height:1.1">
    <span style="font-size:22px;font-weight:700">{{d.pi}}</span>
    <span style="font-size:11px;opacity:.75">{{d.measured ? 'measured' : 'calculated'}}<span ng-if="d.tuning"> · incl. +{{d.tuning}} tuning</span></span>
  </div>
  <span ng-if="!d.class" style="font-size:13px;opacity:.8">{{d.status || 'Rating pending'}}</span>
</div>`,
    replace: true,
    restrict: 'EA',
    link: function (scope) {
      'use strict'
      scope.d = {}
      var colours = {E:'#9e9e9e', D:'#4fc3f7', C:'#81c784', B:'#fff176', A:'#ffb74d', S:'#e57373', R:'#ba68c8', P:'#f06292', X:'#ffffff'}
      scope.colour = function (c) { return colours[c] || '#9e9e9e' }
      scope.$on('BjrmePiCurrent', function (event, data) {
        scope.$evalAsync(function () { scope.d = data || {} })
      })
      bngApi.engineLua('if bjrmePi then bjrmePi.requestState() end')
    }
  }
}])
