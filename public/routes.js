// Every page of the simulated league. app.js and demo.js both read this list.
export const routes={'#matchups':'Matchups','#demo':'Matchups','#team':'Team','#cities':'Cities','#players':'Cities','#league':'League','#standings':'League','#activity':'Activity','#scoring':'Scoring','#forecast':'Forecast','#map':'Map','#data':'Data','#sources':'Sources','#news':'News'}
// Any other hash is a shared league's invite ID.
export const isDemoHash=hash=>!hash||Object.hasOwn(routes,hash)
